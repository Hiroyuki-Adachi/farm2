"""Check deployment safety without starting systemd, the agent, or CUPS."""

import configparser
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys

import pytest


UNIT_DIR = Path(__file__).resolve().parents[1] / "systemd"
NAME = "farm2-printer-agent"


def unit(suffix):
    config = configparser.ConfigParser(interpolation=None)
    config.optionxform = str
    config.read(UNIT_DIR / f"{NAME}.{suffix}")
    return config


def test_installation_forces_test_mode_even_with_existing_real_mode():
    service = unit("service")["Service"]
    command = shlex.split(service["ExecStart"])
    # Substitute only the interpreter/script. Exercise the shipped env prefix.
    assert command[2:] == [
        "/path/to/farm2/printer_agent/.venv/bin/python", "-u",
        "/path/to/farm2/printer_agent/agent.py",
    ]
    result = subprocess.run(
        command[:2] + [sys.executable, "-c",
                       "import os; print(os.environ['TEST_MODE'])"],
        env={**os.environ, "TEST_MODE": "0"},
        check=True, capture_output=True, text=True,
    )
    assert result.stdout.strip() == "1"


def test_cups_is_started_and_ordered_before_agent():
    dependencies = unit("service")["Unit"]
    # Ordering alone must not silently replace the dependency that starts CUPS.
    assert "cups.service" in dependencies["Wants"].split()
    assert "cups.service" in dependencies["After"].split()
    # Result reporting must remain available even if CUPS cannot start.
    assert "cups.service" not in dependencies.get("Requires", "").split()


def test_timer_waits_for_completion_and_targets_single_oneshot():
    service = unit("service")["Service"]
    timer = unit("timer")
    assert service["Type"] == "oneshot"
    assert service.get("RemainAfterExit", "no") == "no"
    assert service["Restart"] == "no"
    assert service["TimeoutStartSec"] == "infinity"
    assert service["User"] != "root"
    assert service["EnvironmentFile"] == "/etc/farm2-printer-agent.env"
    assert timer["Timer"]["OnBootSec"] == "30s"
    assert timer["Timer"]["OnUnitInactiveSec"] == "30s"
    assert timer["Timer"]["AccuracySec"] == "1s"
    assert timer["Timer"]["Unit"] == f"{NAME}.service"
    assert timer["Install"]["WantedBy"] == "timers.target"


@pytest.mark.skipif(not shutil.which("systemd-analyze"),
                    reason="systemd-analyze is not installed")
def test_systemd_verifies_units(tmp_path):
    # Use real executable paths so verification needs no Raspberry Pi checkout.
    service = (UNIT_DIR / f"{NAME}.service").read_text()
    service = service.replace("/path/to/farm2/printer_agent/.venv/bin/python",
                              sys.executable)
    for suffix, content in (
        ("service", service),
        ("timer", (UNIT_DIR / f"{NAME}.timer").read_text()),
    ):
        (tmp_path / f"{NAME}.{suffix}").write_text(content)
    result = subprocess.run(
        ["systemd-analyze", "verify", "--man=no",
         str(tmp_path / f"{NAME}.service"), str(tmp_path / f"{NAME}.timer")],
        capture_output=True, text=True,
    )
    assert result.returncode == 0, result.stdout + result.stderr
