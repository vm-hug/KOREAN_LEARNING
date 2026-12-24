#!/usr/bin/env python3
"""Kiểm tra kết nối Giai đoạn 1. Mặc định chỉ gọi các dịch vụ local."""

import argparse
import getpass
import json
import os
from pathlib import Path
import struct
import sys
import urllib.error
import urllib.parse
import urllib.request
import uuid
import zlib


def config():
    path = Path(__file__).resolve().parents[1] / ".env"
    values = {}
    for line in path.read_text().splitlines():
        if line and not line.startswith("#"):
            key, value = line.split("=", 1)
            values[key] = os.environ.get(key, value)
    return values


def request(url, method="GET", *, token=None, body=None, binary=None, expected=200):
    headers = {}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if body is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(body).encode()
    elif binary:
        headers["Content-Type"], data = binary
    else:
        data = None

    try:
        with urllib.request.urlopen(urllib.request.Request(url, data, headers, method=method), timeout=30) as response:
            status, payload = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, payload = error.code, error.read()
    except urllib.error.URLError as error:
        raise RuntimeError(f"Không kết nối được {urllib.parse.urlsplit(url).hostname}: {error.reason}") from None
    if status != expected:
        path = urllib.parse.urlsplit(url).path
        try:
            detail = json.loads(payload)
            error_code = detail.get("code") or detail.get("error", {}).get("message", "")
        except (ValueError, AttributeError):
            error_code = ""
        raise RuntimeError(f"{method} {path}: cần HTTP {expected}, nhận {status} {error_code}".strip())
    return payload


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def png_image():
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(bytes([0, 28, 124, 117])))
        + chunk(b"IEND", b"")
    )


def firebase_token(settings, live):
    if live:
        require(not settings.get("FIREBASE_AUTH_EMULATOR_HOST"), "Hãy bỏ host emulator trước khi chạy --live.")
        key = settings.get("FIREBASE_LEARNER_WEB_API_KEY")
        require(key, "Thiếu FIREBASE_LEARNER_WEB_API_KEY.")
        email = input("Email của tài khoản Firebase dùng để kiểm tra: ").strip()
        password = getpass.getpass("Mật khẩu kiểm tra: ")
        base = "https://identitytoolkit.googleapis.com"
        endpoint = "signInWithPassword"
    else:
        host = settings.get("FIREBASE_AUTH_EMULATOR_HOST")
        require(host in {"127.0.0.1:9099", "localhost:9099"}, "Kiểm thử demo cần Firebase Auth Emulator cục bộ ở cổng 9099.")
        base = f"http://{host}/identitytoolkit.googleapis.com"
        key, endpoint = "demo-key", "signUp"
        email = f"phase1-{uuid.uuid4().hex}@example.test"
        password = uuid.uuid4().hex

    result = request(
        f"{base}/v1/accounts:{endpoint}?{urllib.parse.urlencode({'key': key})}",
        "POST",
        body={"email": email, "password": password, "returnSecureToken": True},
    )
    return json.loads(result)["idToken"]


def verify_media(api, token, provider, other_token=None):
    boundary = f"korean-learning-{uuid.uuid4().hex}"
    image = png_image()
    form = (
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="smoke.png"\r\n'
        "Content-Type: image/png\r\n\r\n"
    ).encode() + image + f"\r\n--{boundary}--\r\n".encode()
    record = json.loads(request(
        f"{api}/api/v1/media?purpose=AVATAR",
        "POST",
        token=token,
        binary=(f"multipart/form-data; boundary={boundary}", form),
        expected=201,
    ))
    try:
        require(record["provider"] == provider, f"API báo lưu ảnh qua {record['provider']}, cần {provider}.")
        download = request(api + record["contentPath"], token=token)
        require(download.startswith(b"\x89PNG\r\n\x1a\n"), "Không tải được ảnh PNG vừa tạo.")
        if other_token:
            request(api + record["contentPath"], token=other_token, expected=404)
    finally:
        request(f"{api}/api/v1/media/{record['id']}", "DELETE", token=token, expected=204)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--live", action="store_true", help="Dùng Firebase thật và yêu cầu Cloudinary thật.")
    parser.add_argument("--admin", action="store_true", help="Kiểm thêm quyền ADMIN của tài khoản Firebase thật.")
    args = parser.parse_args()
    require(not args.admin or args.live, "--admin dùng cùng --live với tài khoản quản trị đã được cấp quyền.")
    settings = config()
    api = settings.get("API_BASE_URL", "http://localhost:8080").rstrip("/")
    provider = "cloudinary" if args.live else "local"
    require(settings.get("MEDIA_PROVIDER", "local") == provider, f"Hãy đặt MEDIA_PROVIDER={provider} cho chế độ kiểm tra này.")
    if not args.live:
        require(urllib.parse.urlsplit(api).hostname in {"localhost", "127.0.0.1"}, "Kiểm thử demo chỉ dùng backend local.")

    require(json.loads(request(f"{api}/actuator/health"))["status"] == "UP", "Health chưa UP.")
    print("OK Spring Boot và PostgreSQL")
    request(f"{api}/api/v1/me", expected=401)

    token = firebase_token(settings, args.live)
    sync_url = f"{api}/api/v1/auth/sync"
    account = json.loads(request(sync_url, "POST", token=token))
    require(account["id"] == json.loads(request(sync_url, "POST", token=token))["id"], "Đồng bộ đã tạo trùng hồ sơ.")
    request(f"{api}/api/v1/me/settings", token=token)
    print(f"OK Firebase {'thật' if args.live else 'Auth Emulator'} và đồng bộ hồ sơ")

    other_token = None
    if not args.live:
        other_token = firebase_token(settings, live=False)
        request(sync_url, "POST", token=other_token)
        request(f"{api}/api/v1/admin/session", token=other_token, expected=403)
        request(f"{api}/api/v1/me/settings", "PATCH", token=token, body={"timezone": "Asia/Seoul", "dailyNewLimit": 21})
        other = json.loads(request(f"{api}/api/v1/me/settings", token=other_token))
        require(other["dailyNewLimit"] == 15, "Thay đổi cài đặt ảnh hưởng tài khoản khác.")
        print("OK cách ly tài khoản và giới hạn quyền quản trị")
    if args.admin:
        request(f"{api}/api/v1/admin/users?size=1", token=token)
        request(f"{api}/api/v1/admin/audit?size=1", token=token)
        print("OK quyền quản trị và nhật ký")

    verify_media(api, token, provider, other_token)
    print(f"OK tải lên, đọc lại và xóa ảnh qua {provider}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        sys.exit(str(error))
