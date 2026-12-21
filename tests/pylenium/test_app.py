"""Pylenium UI flows — same coverage as the Playwright/Selenium suites.

Pylenium API used here (pyleniumio):
  - `py` fixture: a pylenium.driver.Pylenium instance (plugin-provided)
  - py.visit(url)                       navigate (relative to base_url)
  - py.get('[data-testid="..."]')       find element (waits up to wait_time)
  - element.type(text) / element.click()
  - element.should().be_visible()       assertion with built-in waiting
  - py.contains(text)                   find element containing text

Selectors use ONLY the shared data-testid contract:
login-email, login-password, login-submit, item-title, item-description,
add-item-submit, item-list, item-row, logout.
Demo login: demo@example.com / demo1234 (base_url in pylenium.json).
"""

import time

from pylenium.driver import Pylenium  # noqa: F401  (type hint / documentation)


def login(py: Pylenium, email: str, password: str):
    py.visit("/")
    py.get('[data-testid="login-email"]').type(email)
    py.get('[data-testid="login-password"]').type(password)
    py.get('[data-testid="login-submit"]').click()


def test_wrong_password_shows_error(py: Pylenium, demo_credentials):
    login(py, demo_credentials["email"], "wrong-password")
    # Error copy is app-defined; any of these wordings counts as the error
    # being shown, and we must still be on the login form.
    py.get('[data-testid="login-submit"]').should().be_visible()
    body_text = py.get("body").text().lower()
    assert any(
        word in body_text
        for word in ("invalid", "incorrect", "wrong", "failed", "error", "unauthorized")
    ), f"No login error shown. Page text was: {body_text[:300]!r}"


def test_login_shows_item_list(py: Pylenium, demo_credentials):
    login(py, demo_credentials["email"], demo_credentials["password"])
    py.get('[data-testid="item-list"]').should().be_visible()
    py.get('[data-testid="logout"]').should().be_visible()


def test_add_item_appears_in_list(py: Pylenium, demo_credentials):
    login(py, demo_credentials["email"], demo_credentials["password"])
    py.get('[data-testid="item-list"]').should().be_visible()
    title = f"Pylenium task {int(time.time())}"
    py.get('[data-testid="item-title"]').type(title)
    py.get('[data-testid="item-description"]').type("Created by Pylenium UI test")
    py.get('[data-testid="add-item-submit"]').click()
    py.contains(title).should().be_visible()


def test_view_item_list(py: Pylenium, demo_credentials):
    login(py, demo_credentials["email"], demo_credentials["password"])
    py.get('[data-testid="item-list"]').should().be_visible()
    py.get('[data-testid="item-row"]').should().be_visible()


def test_logout_returns_to_login(py: Pylenium, demo_credentials):
    login(py, demo_credentials["email"], demo_credentials["password"])
    py.get('[data-testid="item-list"]').should().be_visible()
    py.get('[data-testid="logout"]').click()
    py.get('[data-testid="login-email"]').should().be_visible()
    py.get('[data-testid="login-submit"]').should().be_visible()
