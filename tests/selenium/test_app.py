"""Selenium UI flows — same coverage as the Playwright suite.

Selectors use ONLY the shared data-testid contract:
login-email, login-password, login-submit, item-title, item-description,
add-item-submit, item-list, item-row, logout.
Demo login: demo@example.com / demo1234 (frontend http://localhost:8080).
"""

import re
import time

from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

from conftest import DEMO_EMAIL, DEMO_PASSWORD

TIMEOUT = 15


def tid(test_id):
    return (By.CSS_SELECTOR, f'[data-testid="{test_id}"]')


def wait_visible(driver, test_id):
    return WebDriverWait(driver, TIMEOUT).until(
        EC.visibility_of_element_located(tid(test_id))
    )


def wait_clickable(driver, test_id):
    return WebDriverWait(driver, TIMEOUT).until(
        EC.element_to_be_clickable(tid(test_id))
    )


def login(driver, base_url, password=DEMO_PASSWORD):
    driver.get(base_url + "/")
    wait_visible(driver, "login-email").send_keys(DEMO_EMAIL)
    wait_visible(driver, "login-password").send_keys(password)
    wait_clickable(driver, "login-submit").click()


def test_wrong_password_shows_error(driver, base_url):
    login(driver, base_url, password="wrong-password")
    WebDriverWait(driver, TIMEOUT).until(
        lambda d: re.search(
            r"invalid|incorrect|wrong|failed|error|unauthorized",
            d.find_element(By.TAG_NAME, "body").text,
            re.IGNORECASE,
        )
    )
    assert wait_visible(driver, "login-submit").is_displayed()


def test_login_shows_item_list(driver, base_url):
    login(driver, base_url)
    assert wait_visible(driver, "item-list").is_displayed()
    assert wait_visible(driver, "logout").is_displayed()


def test_add_item_appears_in_list(driver, base_url):
    login(driver, base_url)
    wait_visible(driver, "item-list")
    title = f"Selenium task {int(time.time())}"
    wait_visible(driver, "item-title").send_keys(title)
    wait_visible(driver, "item-description").send_keys("Created by Selenium UI test")
    wait_clickable(driver, "add-item-submit").click()
    WebDriverWait(driver, TIMEOUT).until(
        lambda d: any(
            title in row.text for row in d.find_elements(*tid("item-row"))
        )
    )


def test_view_item_list(driver, base_url):
    login(driver, base_url)
    assert wait_visible(driver, "item-list").is_displayed()
    # At least one row should exist (seed data or items added by other tests).
    rows = WebDriverWait(driver, TIMEOUT).until(
        lambda d: d.find_elements(*tid("item-row")) or False
    )
    assert len(rows) >= 1


def test_logout_returns_to_login(driver, base_url):
    login(driver, base_url)
    wait_visible(driver, "item-list")
    wait_clickable(driver, "logout").click()
    assert wait_visible(driver, "login-email").is_displayed()
    assert wait_visible(driver, "login-submit").is_displayed()
