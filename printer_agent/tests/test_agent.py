import fcntl
import json
import os
from dataclasses import replace
from pathlib import Path
import stat
import subprocess
from unittest.mock import Mock

import pytest
import requests
import responses

from agent import Agent, AgentError, Config, LP_TIMEOUT, MAX_PDF_BYTES, main


BASE = "https://farm.example/farm2"
TOKEN = "test-organization-secret"
CLAIM_TOKEN = "a" * 64
JOB = {"id": 123, "claim_token": CLAIM_TOKEN, "copies": 3,
       "media": "iso_a5_148x210mm", "sides": "two-sided-short-edge", "title": "日報用紙"}
PDF = b"%PDF-1.7\nmock document"


@pytest.fixture
def config(tmp_path):
    return Config(BASE, TOKEN, state_dir=tmp_path / "state")


@pytest.fixture(autouse=True)
def lp(monkeypatch):
    mock = Mock(return_value=subprocess.CompletedProcess([], 0, "request id is Canon_LBP244_Direct-456 (1 file(s))\n", ""))
    monkeypatch.setattr(subprocess, "run", mock)
    return mock


@pytest.fixture
def http():
    with responses.RequestsMock(assert_all_requests_are_fired=False) as mock:
        yield mock


def claim(http, job=JOB):
    http.post(BASE + "/api/printer/jobs/claim", json=job)


def no_jobs(http):
    http.post(BASE + "/api/printer/jobs/claim", status=204)


def pdf(http, **kwargs):
    options = {"body": PDF, "content_type": "application/pdf"}
    options.update(kwargs)
    http.get(BASE + "/api/printer/jobs/123/pdf", **options)


def result(http, **kwargs):
    http.post(BASE + "/api/printer/jobs/123/result", **kwargs)


def posted_results(http):
    return [json.loads(call.request.body) for call in http.calls if call.request.url.endswith("/result")]


def pending(config):
    return list(config.state_dir.glob("result-*.json"))


def test_default_config(monkeypatch):
    for name in ("CUPS_QUEUE", "TEST_MODE", "STATE_DIR", "HTTP_TIMEOUT", "MAX_JOBS_PER_RUN"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("FARM2_API_BASE_URL", BASE + "/")
    monkeypatch.setenv("FARM2_PRINTER_TOKEN", TOKEN)
    config = Config.from_env()
    assert config.base_url == BASE
    assert config.test_mode is True
    assert config.http_timeout == 30
    assert config.max_jobs == 5
    assert config.queue == "Canon_LBP244_Direct"


@pytest.mark.parametrize("name,value", [
    ("TEST_MODE", "false"), ("TEST_MODE", ""), ("HTTP_TIMEOUT", "0"),
    ("HTTP_TIMEOUT", "nan"), ("HTTP_TIMEOUT", "inf"), ("MAX_JOBS_PER_RUN", "-1"),
    ("MAX_JOBS_PER_RUN", "1.5"), ("FARM2_PRINTER_TOKEN", ""),
    ("FARM2_PRINTER_TOKEN", "bad\nsecret"), ("CUPS_QUEUE", "-bad"),
    ("STATE_DIR", "relative"), ("FARM2_API_BASE_URL", "ftp://example.com"),
    ("FARM2_API_BASE_URL", "http://farm.example/farm2"),
    ("FARM2_API_BASE_URL", "http://localhost:3000"),
    ("FARM2_API_BASE_URL", "https://example.com?token=secret"),
    ("FARM2_API_BASE_URL", "https://user:secret@example.com"),
])
def test_invalid_config(monkeypatch, name, value):
    monkeypatch.setenv("FARM2_API_BASE_URL", BASE)
    monkeypatch.setenv("FARM2_PRINTER_TOKEN", TOKEN)
    monkeypatch.setenv(name, value)
    with pytest.raises((AgentError, ValueError)):
        Config.from_env()


def test_main_config_error_does_not_leak(monkeypatch, capsys):
    monkeypatch.setenv("FARM2_API_BASE_URL", "https://user:secret@example.com")
    assert main() == 1
    assert "secret" not in capsys.readouterr().out


@pytest.mark.parametrize("status,exit_code", [(204, 0), (401, 1), (500, 1), (302, 1)])
def test_claim_status(config, http, lp, status, exit_code):
    http.post(BASE + "/api/printer/jobs/claim", status=status,
              headers={"Location": "https://other.example/claim"})
    assert Agent(config).run() == exit_code
    assert len(http.calls) == 1
    lp.assert_not_called()


def test_claim_timeout_is_not_retried(config, http, lp):
    http.post(BASE + "/api/printer/jobs/claim", body=requests.Timeout("secret"))
    assert Agent(config).run() == 1
    assert len(http.calls) == 1
    lp.assert_not_called()


@pytest.mark.parametrize("field,value", [("id", "123"), ("id", True), ("copies", 21),
                                        ("copies", 0), ("media", []), ("sides", "invalid"),
                                        ("claim_token", []), ("claim_token", "short")])
def test_invalid_claim_is_not_processed(config, http, lp, field, value):
    claim(http, {**JOB, field: value})
    assert Agent(config).run() == 1
    assert len(http.calls) == 1
    lp.assert_not_called()


def test_test_mode_flow(config, http, lp, capsys):
    claim(http)
    pdf(http)
    result(http, json={"id": 123, "status": "failed"})
    no_jobs(http)
    assert Agent(config).run() == 0
    lp.assert_not_called()
    body = posted_results(http)[0]
    assert body["status"] == "failed"
    assert body["error_message"].startswith("テストモードのため印刷していません: lp ")
    for call in http.calls:
        assert call.request.headers["Authorization"] == f"Bearer {TOKEN}"
        assert CLAIM_TOKEN not in call.request.url
        assert TOKEN not in call.request.url
        if not call.request.url.endswith("claim"):
            assert call.request.headers["X-Claim-Token"] == CLAIM_TOKEN
    assert not pending(config)
    assert not list(config.state_dir.glob("job-*.pdf"))
    events = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert events[0]["title"] == "日報用紙"
    assert events[0]["copies"] == 3


@pytest.mark.parametrize("media", ["iso_a4_210x297mm", "iso_a5_148x210mm"])
@pytest.mark.parametrize("sides", ["one-sided", "two-sided-long-edge", "two-sided-short-edge"])
def test_real_mode_command(config, http, lp, media, sides):
    claim(http, {**JOB, "media": media, "sides": sides})
    pdf(http)
    result(http, status=200)
    no_jobs(http)
    assert Agent(replace(config, test_mode=False)).run() == 0
    args, kwargs = lp.call_args
    assert args[0][:-1] == ["lp", "-d", config.queue, "-n", "3", "-o", f"media={media}", "-o", f"sides={sides}"]
    assert Path(args[0][-1]).parent == config.state_dir
    assert kwargs.get("shell", False) is False
    assert kwargs["timeout"] == LP_TIMEOUT
    assert kwargs["env"]["LC_ALL"] == "C"
    assert posted_results(http) == [{"status": "submitted", "cups_job_id": 456}]


@pytest.mark.parametrize("path", ["/usr/local/bin:/usr/bin:/bin", None])
def test_lp_environment_excludes_secrets(config, lp, monkeypatch, path):
    monkeypatch.setenv("FARM2_PRINTER_TOKEN", TOKEN)
    monkeypatch.setenv("OTHER_SECRET", "unrelated-secret")
    monkeypatch.setenv("CUPS_SERVER", "unintended.example")
    monkeypatch.setenv("LC_ALL", "ja_JP.UTF-8")
    if path is None:
        monkeypatch.delenv("PATH", raising=False)
    else:
        monkeypatch.setenv("PATH", path)

    result = Agent(replace(config, test_mode=False)).print_pdf(JOB, config.state_dir / "job.pdf")

    assert result == {"status": "submitted", "cups_job_id": 456}
    env = lp.call_args.kwargs["env"]
    assert set(env) == {"PATH", "LC_ALL"}
    assert env["PATH"] == (path if path is not None else os.defpath)
    assert env["LC_ALL"] == "C"


@pytest.mark.parametrize("status", [403, 404, 409])
def test_pdf_job_no_longer_available(config, http, lp, status):
    claim(http)
    pdf(http, status=status)
    no_jobs(http)
    assert Agent(config).run() == 0
    assert not posted_results(http)
    lp.assert_not_called()


@pytest.mark.parametrize("options", [
    {"status": 500}, {"body": requests.ConnectionError()},
    {"body": b""}, {"body": b"<html>oops</html>"},
    {"body": PDF, "content_type": "text/html"},
    {"body": b"%PDF-" + b"x" * MAX_PDF_BYTES},
])
def test_pdf_failure_reported(config, http, lp, options):
    claim(http)
    pdf(http, **options)
    result(http, status=200)
    no_jobs(http)
    assert Agent(config).run() == 0
    assert posted_results(http)[0]["status"] == "failed"
    lp.assert_not_called()
    assert not list(config.state_dir.glob("*.pdf"))


def test_pdf_401_stops(config, http, lp):
    claim(http)
    pdf(http, status=401)
    assert Agent(config).run() == 1
    assert len(http.calls) == 2
    assert not posted_results(http)
    lp.assert_not_called()


@pytest.mark.parametrize("failure", [FileNotFoundError(), PermissionError(),
                                      subprocess.CompletedProcess([], 1, "", "printer offline")])
def test_lp_failure(config, http, lp, failure):
    claim(http)
    pdf(http)
    result(http, status=200)
    no_jobs(http)
    if isinstance(failure, Exception):
        lp.side_effect = failure
    else:
        lp.return_value = failure
    assert Agent(replace(config, test_mode=False)).run() == 0
    assert posted_results(http)[0]["status"] == "failed"


@pytest.mark.parametrize("failure", [subprocess.TimeoutExpired("lp", LP_TIMEOUT), OSError(),
                                      subprocess.CompletedProcess([], -15, "", ""),
                                      subprocess.CompletedProcess([], 0, "unparseable", "")])
def test_unknown_submission_never_reported_or_reprinted(config, http, lp, failure):
    claim(http)
    pdf(http)
    no_jobs(http)
    if isinstance(failure, Exception):
        lp.side_effect = failure
    else:
        lp.return_value = failure
    config = replace(config, test_mode=False)
    assert Agent(config).run() == 0
    assert Agent(config).run() == 0
    assert not posted_results(http)
    assert not pending(config)
    lp.assert_called_once()


@pytest.mark.parametrize("report_failure", [500, requests.Timeout("response lost")])
@pytest.mark.parametrize("test_mode", [True, False])
def test_report_retry_only(config, http, lp, report_failure, test_mode):
    config = replace(config, test_mode=test_mode)
    claim(http)
    pdf(http)
    if isinstance(report_failure, int):
        result(http, status=report_failure)
    else:
        result(http, body=report_failure)
    assert Agent(config).run() == 1
    saved = pending(config)[0]
    record = json.loads(saved.read_text())
    assert stat.S_IMODE(saved.stat().st_mode) == 0o600
    assert stat.S_IMODE(config.state_dir.stat().st_mode) == 0o700
    original_body = posted_results(http)[0]
    assert record["result"] == original_body
    http.reset()
    result(http, status=200)
    no_jobs(http)
    assert Agent(config).run() == 0
    assert http.calls[0].request.url.endswith("/result")
    assert posted_results(http) == [original_body]
    assert lp.call_count == (0 if test_mode else 1)
    assert not pending(config)


@pytest.mark.parametrize("status", [200, 403, 404, 409, 422])
def test_terminal_report_removes_pending(config, http, status):
    config.state_dir.mkdir()
    Agent(config).save_result(JOB, {"status": "submitted", "cups_job_id": 456})
    result(http, status=status)
    no_jobs(http)
    assert Agent(config).run() == 0
    assert not pending(config)


@pytest.mark.parametrize("status", [401, 429, 500, 302])
def test_pending_report_error_stops_before_claim(config, http, lp, status):
    config.state_dir.mkdir()
    Agent(config).save_result(JOB, {"status": "submitted", "cups_job_id": 456})
    result(http, status=status)
    assert Agent(config).run() == 1
    assert len(http.calls) == 1
    assert len(pending(config)) == 1
    lp.assert_not_called()


def test_result_durable_before_http(config, http):
    claim(http)
    pdf(http)

    def check_saved(request):
        saved = pending(config)
        assert len(saved) == 1
        assert json.loads(saved[0].read_text())["result"] == json.loads(request.body)
        return 200, {}, "{}"

    http.add_callback(responses.POST, BASE + "/api/printer/jobs/123/result", callback=check_saved)
    no_jobs(http)
    assert Agent(config).run() == 0


def test_cannot_save_result_does_not_report_or_reprint(config, http, lp, monkeypatch):
    claim(http)
    pdf(http)
    agent = Agent(replace(config, test_mode=False))
    monkeypatch.setattr(agent, "save_result", Mock(side_effect=OSError("disk full")))
    assert agent.run() == 1
    assert not posted_results(http)
    lp.assert_called_once()
    assert not list(config.state_dir.glob("*.pdf"))


def test_max_jobs(config, http):
    claim(http)
    pdf(http)
    result(http, status=200)
    assert Agent(replace(config, max_jobs=2)).run() == 0
    assert sum(call.request.url.endswith("/claim") for call in http.calls) == 2


def test_busy_lock(config, http, lp):
    config.state_dir.mkdir()
    with (config.state_dir / "agent.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        assert Agent(config).run() == 0
    assert len(http.calls) == 0
    lp.assert_not_called()


def test_secrets_redacted_and_logs_are_single_line(config, http, lp, capsys):
    claim(http, {**JOB, "title": f"日報\n{TOKEN}\n{CLAIM_TOKEN}"})
    pdf(http)
    lp.return_value = subprocess.CompletedProcess([], 1, "", f"{TOKEN} {CLAIM_TOKEN}\nerror")
    result(http, status=200)
    no_jobs(http)
    assert Agent(replace(config, test_mode=False)).run() == 0
    output = capsys.readouterr().out
    assert TOKEN not in output
    assert CLAIM_TOKEN not in output
    for line in output.splitlines():
        assert isinstance(json.loads(line), dict)
    assert TOKEN not in posted_results(http)[0]["error_message"]
    assert CLAIM_TOKEN not in posted_results(http)[0]["error_message"]


@pytest.mark.parametrize("contents", ["{broken", "[]", '{"id": 123}'])
def test_corrupt_pending_preserved(config, http, contents):
    config.state_dir.mkdir()
    saved = config.state_dir / "result-123.json"
    saved.write_text(contents)
    assert Agent(config).run() == 1
    assert saved.read_text() == contents
    assert not http.calls


def test_different_server_does_not_receive_pending(config, http):
    config.state_dir.mkdir()
    Agent(config).save_result(JOB, {"status": "submitted", "cups_job_id": 456})
    assert Agent(replace(config, base_url="https://another.example")).run() == 1
    assert len(pending(config)) == 1
    assert not http.calls


def test_orphan_pdf_removed_without_printing(config, http, lp):
    config.state_dir.mkdir()
    orphan = config.state_dir / "job-old.pdf"
    orphan.write_bytes(PDF)
    no_jobs(http)
    assert Agent(config).run() == 0
    assert not orphan.exists()
    lp.assert_not_called()
