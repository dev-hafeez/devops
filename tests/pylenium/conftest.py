"""Pylenium fixtures.

The `py` fixture (a pylenium.driver.Pylenium instance) is provided by the
pyleniumio pytest plugin — do NOT redefine it here. Configuration (base_url,
headless Chrome, wait time) lives in pylenium.json next to this file.
Override the target at runtime with:  pytest --base_url=http://localhost:8080
"""

import os

import pytest

DEMO_EMAIL = os.environ.get("DEMO_EMAIL", "demo@example.com")
DEMO_PASSWORD = os.environ.get("DEMO_PASSWORD", "demo1234")


@pytest.fixture(scope="session")
def demo_credentials():
    return {"email": DEMO_EMAIL, "password": DEMO_PASSWORD}
