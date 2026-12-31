"""Run the C/F HTTP flow against a private, short-lived sandbox JAR."""
import http.client
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile
import time
from datetime import datetime


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def exercise(port, password):
    tokens = {}

    def send(user, path, body):
        headers = {"Content-Type": "application/json"}
        if user:
            headers["Authorization"] = "Bearer " + tokens[user]
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=10)
        try:
            conn.request("GET" if body is None else "POST", "/api/v1" + path,
                         None if body is None else json.dumps(body), headers)
            response = conn.getresponse()
            result = json.load(response)
        finally:
            conn.close()
        return response.status, result

    def request(user, path, body=None, status=200, code="OK"):
        actual, result = send(user, path, body)
        check(actual == status and result["code"] == code and result["traceId"] and result["message"],
              f"{user} {path}: expected {status} {code}, got HTTP {actual}")
        return result.get("data")

    # Tomcat can start before the sandbox account transaction commits.
    deadline = time.monotonic() + 15
    while True:
        status, login = send(None, "/auth/login", {"username": "stu403", "password": password})
        if status == 200 and login["code"] == "OK":
            tokens["stu403"] = login["data"]["token"]
            break
        check(status == 401 and time.monotonic() < deadline, f"Sandbox login failed (HTTP {status})")
        time.sleep(0.25)
    for user in ("manager", "repair", "stu404"):
        login = request(None, "/auth/login", {"username": user, "password": password})
        tokens[user] = login["token"]

    form = {"dormId": "d-403", "title": "主灯闪烁", "description": "开灯后持续闪烁"}
    ticket = request("stu403", "/tickets", form, 201)
    key = ticket["ticketId"]
    path = "/tickets/" + key + "/actions"
    check(ticket["status"] == "OPEN" and ticket["assigneeId"] is None, "initial state")
    check(ticket["creatorId"] == "u-01" and all(ticket[k] == v for k, v in form.items()), "form")
    assign = {"action": "ASSIGN", "assigneeId": "u-04", "note": "请检查主灯"}
    request("stu404", path, assign, 403, "FORBIDDEN")
    check(request("repair", "/tickets") == [], "unassigned technician visibility")
    check(request("stu404", "/tickets") == [], "other building visibility")

    states = ["OPEN"]
    for user, body, expected in [
        ("manager", assign, "ASSIGNED"),
        ("repair", {"action": "START"}, "IN_PROGRESS"),
        ("repair", {"action": "COMPLETE"}, "RESOLVED"),
        ("stu403", {"action": "CONFIRM"}, "CLOSED"),
    ]:
        rows = request(user, "/tickets")
        check(len(rows) == 1 and rows[0]["ticketId"] == key and rows[0]["status"] == states[-1]
              and rows[0]["allowedActions"] == [body["action"]], f"{user} action {expected}")
        updated = request(user, path, body)
        states.append(expected)
        check(updated["status"] == expected and updated["assigneeId"] == "u-04", expected)
        check([h["status"] for h in updated["history"]] == states, "history " + expected)
        if expected == "RESOLVED":
            request(user, path, body, 409, "CONFLICT")
    check(updated["allowedActions"] == [], "closed actions")
    check([h["actorId"] for h in updated["history"]] == ["u-01", "u-03", "u-04", "u-04", "u-01"],
          "history actors")
    for row in updated["history"]:
        check(timestamp(row["occurredAt"]), "history timezone")
    print("PASS T6 HTTP: OPEN -> ASSIGNED -> IN_PROGRESS -> RESOLVED -> CLOSED, 403/409")

    for user, count in {"stu403": 3, "manager": 1, "repair": 2, "stu404": 0}.items():
        check(request(user, "/tickets") == ([updated] if count else []), user + " refresh")
        inbox = request(user, "/notifications")
        check(len(inbox) == count and len({n["notificationId"] for n in inbox}) == count,
              user + " notification count")
        check(all(n["resourceId"] == key and n["title"] and timestamp(n["createdAt"])
                  for n in inbox), user + " notification fields")
        check(request(user, "/notifications") == inbox, user + " duplicate refresh")
    print("PASS T7 HTTP refresh only: stable history, isolated inboxes, no duplicates")


def timestamp(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00")).tzinfo is not None


def startup_failure(log, exit_code):
    # Only return known categories. Raw Spring logs may contain configuration values.
    data = log.read_bytes()
    for marker, hint in [
        (b"UnsupportedClassVersionError", "check that JAVA_HOME points to JDK 17"),
        (b"Invalid or corrupt jarfile", "invalid boot JAR, run mvn clean package"),
        (b"no main manifest attribute", "not an executable boot JAR"),
        (b"FlywayException", "sandbox database migration failed"),
        (b"OutOfMemoryError", "JVM ran out of memory"),
        (b"BindException", "could not bind the local HTTP port"),
    ]:
        if marker in data:
            return RuntimeError(f"Sandbox startup failed (exit={exit_code}): {hint}")
    reason = "no Tomcat port after 60s" if exit_code is None else f"exit={exit_code}"
    return RuntimeError(f"Sandbox startup failed ({reason}). Check java -version and rebuild the boot JAR.")


def main():
    target = Path(__file__).resolve().parents[2] / "dormlink-boot" / "target"
    jars = list(target.glob("dormlink-boot-*.jar"))
    check(len(jars) == 1, "Expected one boot JAR. Run mvn clean package in server first.")
    java = str(Path(os.environ["JAVA_HOME"]) / "bin" / "java") if os.getenv("JAVA_HOME") else "java"
    password = secrets.token_hex(16)
    env = {k: os.environ[k] for k in ("PATH", "SystemRoot", "TEMP", "TMP", "LANG") if k in os.environ}
    env["DORMLINK_DEMO_PASSWORD"] = password
    with tempfile.TemporaryDirectory() as work:
        log = Path(work) / "boot.log"
        command = [java, f"-Djava.io.tmpdir={work}", "-jar", str(jars[0]), "--spring.profiles.active=sandbox",
                   "--server.address=127.0.0.1", "--server.port=0"]
        with log.open("wb") as output:
            process = subprocess.Popen(command, cwd=work, env=env, stdout=output, stderr=subprocess.STDOUT)
            try:
                deadline = time.monotonic() + 60
                while time.monotonic() < deadline and process.poll() is None:
                    match = re.search(rb"Tomcat started on port (\d+)", log.read_bytes())
                    if match:
                        exercise(int(match[1]), password)
                        return
                    time.sleep(0.25)
                raise startup_failure(log, process.poll())
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()


if __name__ == "__main__":
    main()
