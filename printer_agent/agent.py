"""farm2 printer agent: one invocation claims at most MAX_JOBS_PER_RUN jobs."""

import fcntl
import json
import math
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from urllib.parse import urlsplit

import requests


MAX_PDF_BYTES = 5 * 1024 * 1024
LP_TIMEOUT = 60
MEDIA = {"iso_a4_210x297mm", "iso_a5_148x210mm"}
SIDES = {"one-sided", "two-sided-long-edge", "two-sided-short-edge"}


class AgentError(Exception):
    """An operational error with a safe, token-free message."""


class Unauthorized(AgentError):
    pass


@dataclass(frozen=True)
class Config:
    base_url: str
    token: str
    queue: str = "Canon_LBP244_Direct"
    test_mode: bool = True
    state_dir: Path = Path("/var/lib/farm2-printer-agent")
    http_timeout: float = 30
    max_jobs: int = 5

    @classmethod
    def from_env(cls):
        base_url = os.environ.get("FARM2_API_BASE_URL", "").rstrip("/")
        token = os.environ.get("FARM2_PRINTER_TOKEN", "")
        url = urlsplit(base_url)
        if (url.scheme != "https" or not url.netloc
                or url.username or url.password or url.query or url.fragment):
            raise AgentError("FARM2_API_BASE_URL に有効なHTTPSのAPI URLを設定してください")
        if not token.strip() or any(c.isspace() for c in token):
            raise AgentError("FARM2_PRINTER_TOKEN を設定してください（空白は使用できません）")
        mode = os.environ.get("TEST_MODE", "1")
        if mode not in {"0", "1"}:
            raise AgentError("TEST_MODE は 0 または 1 を指定してください")
        queue = os.environ.get("CUPS_QUEUE", "Canon_LBP244_Direct")
        if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_.-]*", queue):
            raise AgentError("CUPS_QUEUE に有効なキュー名を設定してください")
        try:
            timeout = float(os.environ.get("HTTP_TIMEOUT", "30"))
            max_jobs = int(os.environ.get("MAX_JOBS_PER_RUN", "5"))
            if not math.isfinite(timeout) or timeout <= 0 or max_jobs <= 0:
                raise ValueError
        except ValueError:
            raise AgentError("HTTP_TIMEOUT と MAX_JOBS_PER_RUN は正の数を指定してください") from None
        state_dir = Path(os.environ.get("STATE_DIR", "/var/lib/farm2-printer-agent"))
        if not state_dir.is_absolute():
            raise AgentError("STATE_DIR は絶対パスを指定してください")
        return cls(base_url, token, queue, mode == "1", state_dir, timeout, max_jobs)


class Agent:
    def __init__(self, config, session=None):
        self.config = config
        self.session = session or requests.Session()
        self.secrets = {config.token}

    def redact(self, value):
        text = str(value)
        for secret in sorted(self.secrets, key=len, reverse=True):
            if secret:
                text = text.replace(secret, "[REDACTED]")
        return text

    def log(self, event, **fields):
        # JSON escapes line breaks in titles, commands and error messages.
        safe = {key: self.redact(value) if isinstance(value, str) else value
                for key, value in fields.items()}
        print(json.dumps({"event": event, **safe}, ensure_ascii=False), flush=True)

    def request(self, method, path, claim_token=None, **kwargs):
        headers = {"Authorization": f"Bearer {self.config.token}"}
        if claim_token:
            headers["X-Claim-Token"] = claim_token
        # Never follow redirects: custom claim headers must stay on this endpoint.
        response = self.session.request(
            method, f"{self.config.base_url}/api/printer/jobs/{path}",
            headers=headers, timeout=self.config.http_timeout,
            allow_redirects=False, **kwargs,
        )
        if response.status_code == 401:
            response.close()
            raise Unauthorized("トークンが無効です")
        return response

    def claim(self):
        try:
            with self.request("POST", "claim") as response:
                if response.status_code == 204:
                    return None
                if response.status_code != 200:
                    raise AgentError(f"claim に失敗しました: HTTP {response.status_code}")
                job = response.json()
        except (requests.RequestException, ValueError):
            # Do not retry claim, even if the server may have accepted the request.
            raise AgentError("claim の通信またはレスポンスが不正です") from None
        if isinstance(job, dict) and isinstance(job.get("claim_token"), str):
            self.secrets.add(job["claim_token"])
        if (not isinstance(job, dict)
                or type(job.get("id")) is not int or job["id"] <= 0
                or not isinstance(job.get("claim_token"), str)
                or not re.fullmatch(r"[0-9a-f]{64}", job.get("claim_token", ""))
                or type(job.get("copies")) is not int or not 1 <= job["copies"] <= 20
                or not isinstance(job.get("media"), str) or not isinstance(job.get("sides"), str)
                or job.get("media") not in MEDIA or job.get("sides") not in SIDES
                or not isinstance(job.get("title"), str)):
            raise AgentError("claim のジョブ情報が不正です（再確保しません）")
        self.log("claimed", id=job["id"], title=job["title"], copies=job["copies"])
        return job

    def download_pdf(self, job, target):
        try:
            with self.request("GET", f"{job['id']}/pdf", job["claim_token"], stream=True) as response:
                status = response.status_code
                if status in {403, 404, 409}:
                    self.log("pdf_skipped", id=job["id"], http_status=status)
                    return False
                if status != 200:
                    raise AgentError(f"PDF取得に失敗しました: HTTP {status}")
                if response.headers.get("Content-Type", "").split(";")[0].strip().lower() != "application/pdf":
                    raise AgentError("PDFのContent-Typeが不正です")
                size = 0
                with target.open("wb") as pdf:
                    for chunk in response.iter_content(chunk_size=65536):
                        size += len(chunk)
                        if size > MAX_PDF_BYTES:
                            raise AgentError("PDFが5MBを超えています")
                        pdf.write(chunk)
                with target.open("rb") as pdf:
                    if pdf.read(5) != b"%PDF-":
                        raise AgentError("PDFが空か、PDF形式ではありません")
        except requests.RequestException:
            raise AgentError("PDF取得中に通信エラーが発生しました") from None
        return True

    def print_pdf(self, job, pdf):
        command = ["lp", "-d", self.config.queue, "-n", str(job["copies"]),
                   "-o", f"media={job['media']}", "-o", f"sides={job['sides']}", str(pdf)]
        self.log("print_command", id=job["id"], command=shlex.join(command), test_mode=self.config.test_mode)
        if self.config.test_mode:
            return self.failure("テストモードのため印刷していません: " + shlex.join(command))
        try:
            completed = subprocess.run(command, capture_output=True, text=True,
                                       encoding="utf-8", errors="replace",
                                       timeout=LP_TIMEOUT,
                                       env={"PATH": os.environ.get("PATH", os.defpath), "LC_ALL": "C"})
        except FileNotFoundError:
            return self.failure("lp コマンドが見つかりません")
        except PermissionError:
            return self.failure("lp コマンドを実行する権限がありません")
        except (subprocess.TimeoutExpired, OSError):
            self.log("print_unknown", id=job["id"], reason="lp の投入成否が不明です（再投入・結果報告しません）")
            return None
        if completed.returncode < 0:
            self.log("print_unknown", id=job["id"], reason="lp がシグナルで終了しました")
            return None
        if completed.returncode != 0:
            return self.failure(completed.stderr.strip() or f"lp が終了コード {completed.returncode} で失敗しました")
        match = re.search(r"request id is \S+-([1-9][0-9]*)\s", completed.stdout)
        if not match:
            self.log("print_unknown", id=job["id"], reason="lp は成功しましたがジョブ番号が不明です")
            return None
        return {"status": "submitted", "cups_job_id": int(match[1])}

    def failure(self, message):
        return {"status": "failed", "error_message": self.redact(message)[:1000]}

    def sync_state_dir(self):
        fd = os.open(self.config.state_dir, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)

    def save_result(self, job, result):
        # Persist BEFORE the first report so a crash cannot lose an unsent result.
        record = {"id": job["id"], "claim_token": job["claim_token"], "result": result,
                  "base_url": self.config.base_url}
        path = self.config.state_dir / f"result-{job['id']}.json"
        fd, temp_name = tempfile.mkstemp(prefix=".result-", dir=self.config.state_dir)
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as output:
                json.dump(record, output, ensure_ascii=False)
                output.flush()
                os.fsync(output.fileno())
            os.replace(temp_name, path)
            self.sync_state_dir()
        finally:
            Path(temp_name).unlink(missing_ok=True)
        return path, record

    def report(self, path, record):
        try:
            with self.request("POST", f"{record['id']}/result", record["claim_token"],
                              json=record["result"]) as response:
                status = response.status_code
        except requests.RequestException:
            self.log("result_pending", id=record["id"], reason="通信エラー（報告のみ次回再送）")
            return False
        if status in {200, 403, 404, 409, 422}:
            self.log("result_reported" if status == 200 else "result_rejected",
                     id=record["id"], status=record["result"]["status"], http_status=status)
            path.unlink()
            self.sync_state_dir()
            return True
        self.log("result_pending", id=record["id"], http_status=status)
        return False

    def retry_results(self):
        pending = []
        # Read every claim token before logging any record contents.
        for path in sorted(self.config.state_dir.glob("result-*.json")):
            try:
                record = json.loads(path.read_text(encoding="utf-8"))
                if (not isinstance(record, dict) or type(record.get("id")) is not int
                        or record["id"] <= 0
                        or not isinstance(record.get("claim_token"), str)
                        or not re.fullmatch(r"[0-9a-f]{64}", record["claim_token"])
                        or not isinstance(record.get("result"), dict)
                        or record.get("base_url") != self.config.base_url):
                    raise ValueError
                result = record["result"]
                if not ((result.get("status") == "submitted"
                         and type(result.get("cups_job_id")) is int and result["cups_job_id"] > 0)
                        or (result.get("status") == "failed"
                            and isinstance(result.get("error_message"), str) and result["error_message"].strip())):
                    raise ValueError
            except (ValueError, UnicodeError):
                raise AgentError("保存結果が不正かAPIのURLが異なります。ファイルを保持して終了します") from None
            self.secrets.add(record["claim_token"])
            pending.append((path, record))
        for path, record in pending:
            if not self.report(path, record):
                return False
        return True

    def process(self, job):
        fd, filename = tempfile.mkstemp(prefix="job-", suffix=".pdf", dir=self.config.state_dir)
        os.close(fd)
        pdf = Path(filename)
        try:
            try:
                if not self.download_pdf(job, pdf):
                    return True
            except Unauthorized:
                raise
            except (AgentError, OSError) as error:
                result = self.failure(str(error) if isinstance(error, AgentError) else "PDFの保存に失敗しました")
            else:
                result = self.print_pdf(job, pdf)
            if result is None:
                return True
            path, record = self.save_result(job, result)
            return self.report(path, record)
        finally:
            pdf.unlink(missing_ok=True)

    def run(self):
        state = self.config.state_dir
        try:
            state.mkdir(parents=True, exist_ok=True, mode=0o700)
            state.chmod(0o700)
            with (state / "agent.lock").open("a") as lock:
                os.chmod(lock.name, 0o600)
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    self.log("already_running")
                    return 0
                if not self.retry_results():
                    return 1
                # PDFs left by a crashed process are never printed again.
                for orphan in state.glob("job-*.pdf"):
                    orphan.unlink()
                for _ in range(self.config.max_jobs):
                    job = self.claim()
                    if job is None:
                        self.log("no_jobs")
                        break
                    if not self.process(job):
                        return 1
            return 0
        except AgentError as error:
            self.log("error", message=str(error))
            return 1
        except OSError:
            self.log("error", message="状態ファイルの読み書きに失敗しました。権限と空き容量を確認してください")
            return 1


def main():
    try:
        config = Config.from_env()
    except (AgentError, ValueError):
        # Configuration may contain secrets; never print raw environment values.
        print(json.dumps({"event": "config_error", "message": "環境変数の設定が不正です。READMEを確認してください"},
                         ensure_ascii=False), flush=True)
        return 1
    with requests.Session() as session:
        return Agent(config, session).run()


if __name__ == "__main__":
    sys.exit(main())
