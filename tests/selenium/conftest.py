"""Selenium fixtures.

Uses Selenium Manager (built into Selenium >= 4.6) to resolve the matching
ChromeDriver automatically — webdriver-manager is NOT required. A Chrome /
Chromium browser must be installed (CI images provide one).
"""

import os

import pytest
from selenium import webdriver
from selenium.webdriver.chrome.options import Options

BASE_URL = os.environ.get("BASE_URL", "http://localhost:8080")
DEMO_EMAIL = os.environ.get("DEMO_EMAIL", "demo@example.com")
DEMO_PASSWORD = os.environ.get("DEMO_PASSWORD", "demo1234")


@pytest.fixture(scope="session")
def base_url():
    return BASE_URL


@pytest.fixture()
def driver():
    options = Options()
    options.add_argument("--headless=new")
    options.add_argument("--no-sandbox")  # required in most CI containers
    options.add_argument("--disable-dev-shm-usage")  # small /dev/shm in Docker
    options.add_argument("--window-size=1280,900")
    drv = webdriver.Chrome(options=options)
    drv.implicitly_wait(0)  # explicit waits only — see test_app.py helpers
    yield drv
    drv.quit()
