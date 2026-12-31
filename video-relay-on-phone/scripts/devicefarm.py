#!/usr/bin/env python3
"""Run the relay test app on an AWS Device Farm phone, one phase after another.

A phase is `name:seconds:screen:location`, for example `locked:1800:locked:on`. screen is `on`,
`locked` or (iOS) `background`; location is the iOS location background mode, `on` or `off`. The script
records when each phase ran; scripts/analyse.py matches that with what the server received.

Needs RTSP_URL and SRT_URL in the environment.
"""

import argparse
import base64
import datetime
import json
import os
import time
import urllib.request

import boto3
from appium import webdriver
from appium.options.common import AppiumOptions

BUNDLE = "nz.tak.relayspike"


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def log(*message):
    print(datetime.datetime.now().strftime("%H:%M:%S"), *message, flush=True)


def upload(farm, project, path, kind):
    u = farm.create_upload(projectArn=project, name=os.path.basename(path), type=kind)["upload"]
    with open(path, "rb") as f:
        request = urllib.request.Request(u["url"], data=f.read(), method="PUT")
    urllib.request.urlopen(request).close()
    while True:
        u = farm.get_upload(arn=u["arn"])["upload"]
        if u["status"] == "SUCCEEDED":
            return u["arn"]
        if u["status"] == "FAILED":
            raise RuntimeError("upload failed: " + u.get("message", ""))
        time.sleep(5)


def launch(driver, platform, background):
    rtsp, srt = os.environ["RTSP_URL"], os.environ["SRT_URL"]
    if platform == "ios":
        driver.execute_script("mobile: terminateApp", {"bundleId": BUNDLE})
        driver.execute_script("mobile: launchApp", {
            "bundleId": BUNDLE,
            "arguments": ["-rtsp", rtsp, "-srt", srt, "-background", background],
        })
        for _ in range(10):
            try:
                driver.execute_script("mobile: alert", {"action": "accept", "buttonLabel": "Allow While Using App"})
                log("accepted the location prompt")
                break
            except Exception:  # no alert on screen
                time.sleep(1)
    else:
        driver.execute_script("mobile: terminateApp", {"appId": BUNDLE})
        link = base64.urlsafe_b64encode(f"{rtsp}\n{srt}".encode()).decode()
        driver.execute_script("mobile: deepLink", {"url": "relayspike://start/" + link, "package": BUNDLE})


def status(driver, platform):
    """The status JSON the app shows."""
    if platform == "ios":
        return driver.find_element("accessibility id", "status").get_attribute("label")
    return driver.find_element("class name", "android.widget.TextView").text


def history(driver, platform):
    """What the app recorded about its own state, read before it is closed."""
    if platform == "ios":
        return driver.find_element("accessibility id", "history").get_attribute("label").splitlines()
    return [e["message"] for e in driver.get_log("logcat")
            if "RelaySpike" in e["message"] or ("AndroidRuntime" in e["message"] and " E " in e["message"])]


def terminate(driver, platform):
    driver.execute_script("mobile: terminateApp", {("bundleId" if platform == "ios" else "appId"): BUNDLE})


def lock(driver, platform):
    """Turns the screen off. Returns how, for the record."""
    if platform == "ios":
        try:
            driver.execute_script("mobile: lock", {})
            return "mobile: lock"
        except Exception as e:
            log("mobile: lock failed:", str(e).splitlines()[0][:200])
        try:  # the power button as a HID event (consumer page, usage 0x30)
            driver.execute_script("mobile: performIoHidEvent", {"page": 12, "usage": 48, "durationSeconds": 0.1})
            time.sleep(3)
            if driver.execute_script("mobile: isLocked"):
                return "power button event"
        except Exception as e:
            log("power button event failed:", str(e).splitlines()[0][:200])
        # last resort: another app in front, which puts ours in the background
        driver.execute_script("mobile: activateApp", {"bundleId": "com.apple.Preferences"})
        return "background only"
    else:
        driver.press_keycode(223)  # sleep; "mobile: lock" times out on some phones
        return "sleep key"


def unlock(driver, platform):
    if platform == "ios":
        unlock(driver, platform)
    else:
        driver.press_keycode(224)  # wake up
        driver.press_keycode(82)  # dismiss a keyguard without a PIN


def run_phase(driver, platform, phase):
    name, seconds, screen, background = phase.split(":")
    record = {"name": name, "seconds": int(seconds), "screen": screen, "background": background}
    if platform == "android":
        driver.get_log("logcat")  # drop what came before this phase
    launch(driver, platform, background)
    time.sleep(10)
    record["statusAtStart"] = status(driver, platform)
    log(name, "status", record["statusAtStart"])
    record["start"] = now()
    if screen == "background":
        driver.execute_script("mobile: activateApp", {"bundleId": "com.apple.Preferences"})
        time.sleep(3)
        record["inFront"] = driver.execute_script("mobile: activeAppInfo").get("bundleId")
        log(name, "in front:", record["inFront"])
    if screen == "locked":
        record["lockMethod"] = lock(driver, platform)
        log(name, "lock method:", record["lockMethod"])
        time.sleep(3)
        record["lockedAtStart"] = driver.execute_script("mobile: isLocked")
        log(name, "locked:", record["lockedAtStart"])

    end = time.monotonic() + int(seconds)
    while time.monotonic() < end:
        time.sleep(min(60, max(0, end - time.monotonic())))
        locked = driver.execute_script("mobile: isLocked")  # also keeps the session open
        log(name, "locked" if locked else "unlocked", f"{max(0, end - time.monotonic()):.0f} s left")

    if screen == "locked":
        record["lockedAtEnd"] = driver.execute_script("mobile: isLocked")
    record["end"] = now()
    if screen == "background":
        record["inFrontAtEnd"] = driver.execute_script("mobile: activeAppInfo").get("bundleId")
        driver.execute_script("mobile: activateApp", {"bundleId": BUNDLE})
        time.sleep(3)
    if screen == "locked":
        try:
            unlock(driver, platform)
        except Exception as e:
            log("unlock failed:", str(e).splitlines()[0][:200])
        if platform == "ios":
            driver.execute_script("mobile: activateApp", {"bundleId": BUNDLE})
        time.sleep(3)
    try:
        record["statusAtEnd"] = status(driver, platform)
    except Exception as e:  # the app may have been removed from the screen
        record["statusAtEnd"] = "unreadable: " + type(e).__name__
    log(name, "status", record["statusAtEnd"])
    try:
        record["history"] = history(driver, platform)
    except Exception as e:
        record["history"] = ["unreadable: " + type(e).__name__]
    for line in record["history"][:3] + record["history"][-3:]:
        log(name, "app:", line[:300])
    terminate(driver, platform)
    time.sleep(10)
    return record


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--platform", choices=["ios", "android"], required=True)
    parser.add_argument("--project", required=True, help="Device Farm project ARN")
    parser.add_argument("--device", required=True, help="Device Farm device ARN")
    parser.add_argument("--app", required=True, help="unsigned .ipa or .apk")
    parser.add_argument("--out", required=True)
    parser.add_argument("phases", nargs="+")
    args = parser.parse_args()

    farm = boto3.client("devicefarm", region_name="us-west-2")
    kind = "IOS_APP" if args.platform == "ios" else "ANDROID_APP"
    app = upload(farm, args.project, args.app, kind)
    log("uploaded")

    session = farm.create_remote_access_session(
        projectArn=args.project, deviceArn=args.device, name="relay-spike-" + args.platform,
        interactionMode="NO_VIDEO", skipAppResign=False,
    )["remoteAccessSession"]
    arn = session["arn"]
    driver = None
    try:
        while session["status"] != "RUNNING":
            if session["status"] == "COMPLETED":
                raise RuntimeError("session ended: " + session.get("message", ""))
            time.sleep(10)
            session = farm.get_remote_access_session(arn=arn)["remoteAccessSession"]
        device = session["device"]
        log("session running on", device["name"], device["os"])

        farm.install_to_remote_access_session(remoteAccessSessionArn=arn, appArn=app)

        options = AppiumOptions()
        options.load_capabilities({
            "platformName": "iOS" if args.platform == "ios" else "Android",
            "appium:automationName": "XCUITest" if args.platform == "ios" else "UiAutomator2",
            "appium:newCommandTimeout": 600,
        })
        driver = webdriver.Remote(session["endpoints"]["remoteDriverEndpoint"], options=options)

        key = {("bundleId" if args.platform == "ios" else "appId"): BUNDLE}
        for _ in range(30):  # the install finishes after the call returns
            if driver.execute_script("mobile: isAppInstalled", key):
                break
            time.sleep(5)
        else:
            raise RuntimeError("the app was not installed")
        log("installed")

        result = {"device": device["name"], "os": device["os"], "phases": []}
        for phase in args.phases:
            result["phases"].append(run_phase(driver, args.platform, phase))
            with open(args.out, "w") as f:
                json.dump(result, f, indent=2)
    finally:
        if driver:
            try:  # a phone can go on running the app for a while after its session ends
                terminate(driver, args.platform)
            except Exception:
                pass
            try:
                driver.quit()
            except Exception:
                pass
        farm.stop_remote_access_session(arn=arn)
        log("session stopped")


if __name__ == "__main__":
    main()
