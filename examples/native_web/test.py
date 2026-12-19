"""Run against a disposable, initialized DB as its owner. Takes an exclusive tasks lock."""
import concurrent.futures
import http.client
import json
import os
import socket
import subprocess
import time

address = ("127.0.0.1", int(os.getenv("PORT", "8080")))


def request(method, path, body=None, code=200):
    client = http.client.HTTPConnection(*address, timeout=7)
    try:
        client.request(method, path, body, {"X-Rattle": "1"})
        response = client.getresponse()
        data = response.read()
        assert response.status == code, (path, response.status, data[:256])
        assert int(response.getheader("Content-Length")) == len(data)
        return json.loads(data)
    finally:
        client.close()


assert request("GET", "/health") == {"ok": True}
assert request("GET", "/ready") is True
request("POST", "/tasks", b" ", 400)
request("POST", "/tasks", b"x" * 4097, 413)
request("GET", "/tasks/0", code=400)
request("GET", "/invalid", code=404)
title = "Проверка 🐀 '); SELECT 42; --"
item = request("POST", "/tasks", title.encode(), 201)
assert item["title"] == title and not item["done"]
path = f"/tasks/{item['id']}"
assert request("GET", path) == item
assert item in request("GET", "/tasks")
assert request("PATCH", path)["done"]
assert request("DELETE", path)["title"] == title
request("GET", path, code=404)
print("CRUD, UTF-8, bound parameters, HTTP errors: ok")

with socket.create_connection(address, timeout=2) as slow:
    slow.sendall(b"GET /health HTTP/1.1\r\nHost: localhost\r\n")
    assert request("GET", "/health")["ok"]
    slow.sendall(b"\r\n")
    assert slow.recv(256).startswith(b"HTTP/1.1 200")
print("Fragmented HTTP: ok")

def sql(proc, text):
    print(text + ";", file=proc.stdin, flush=True)
    return proc.stdout.readline().strip()


# Wait for 8 backends to actually block on the table, not a guessed delay.
with subprocess.Popen(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"], text=True,
                      stdin=subprocess.PIPE, stdout=subprocess.PIPE) as lock:
    assert sql(lock, "BEGIN; LOCK TABLE tasks IN ACCESS EXCLUSIVE MODE; SELECT 1") == "1"
    with concurrent.futures.ThreadPoolExecutor(8) as workers:
        blocked = [workers.submit(request, "GET", "/tasks") for _ in range(8)]
        try:
            limit = time.monotonic() + 2
            while sql(lock, "SELECT count(*) FROM pg_locks WHERE relation='tasks'::regclass "
                      "AND database=(SELECT oid FROM pg_database WHERE datname=current_database()) "
                      "AND NOT granted") != "8":
                assert time.monotonic() < limit, "connection pool did not saturate"
                time.sleep(.02)
            start = time.monotonic()
            assert request("GET", "/health")["ok"]
            delay = time.monotonic() - start
            assert delay < 1 and not any(task.done() for task in blocked)
            request("GET", "/ready", code=503)
            print(f"8 blocked PG queries, /health {delay*1000:.2f} ms, pool limit: ok")
        finally:
            sql(lock, "ROLLBACK; SELECT 1")
        for task in blocked:
            assert isinstance(task.result(), list)
    lock.stdin.close()
assert request("GET", "/ready") is True
print("Pool reuse after unlock: ok")

# One JSON value spans multiple PostgreSQL reads.
large = "я" * 256
paths = []
try:
    for _ in range(24):
        created = request("POST", "/tasks", large.encode(), 201)
        paths.append(f"/tasks/{created['id']}")
    rows = request("GET", "/tasks")
    assert len(rows) >= len(paths)
    assert all(row["title"] == large for row in rows[:len(paths)])
finally:
    for path in paths:
        request("DELETE", path)
print("Large multi-read database reply: ok")

# A statement timeout must discard this session without poisoning the rest.
with subprocess.Popen(["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"], text=True,
                      stdin=subprocess.PIPE, stdout=subprocess.PIPE) as lock:
    assert sql(lock, "BEGIN; LOCK TABLE tasks IN ACCESS EXCLUSIVE MODE; SELECT 1") == "1"
    try:
        request("GET", "/tasks", code=503)
    finally:
        sql(lock, "ROLLBACK; SELECT 1")
        lock.stdin.close()
assert isinstance(request("GET", "/tasks"), list)
print("Statement timeout and recovery: ok")
