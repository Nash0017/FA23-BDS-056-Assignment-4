"""Validate GitHub push deliveries and enqueue the Jenkins pipeline."""

import base64
import hashlib
import hmac
import http.cookiejar
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.error import URLError
from urllib.request import HTTPCookieProcessor, Request, build_opener

RUNTIME = Path('/opt/assignment4/ops/jenkins/runtime')
JENKINS_URL = 'http://127.0.0.1:8080'
REPO = 'Nash0017/FA23-BDS-056-Assignment-4'
MAX_EVENT_BYTES = 1024 * 1024


def enqueue_build():
    password = (RUNTIME / 'jenkins-admin').read_text().strip()
    auth = base64.b64encode(f'assignment-admin:{password}'.encode()).decode()
    headers = {'Authorization': f'Basic {auth}'}
    session = build_opener(HTTPCookieProcessor(http.cookiejar.CookieJar()))
    with session.open(Request(JENKINS_URL + '/crumbIssuer/api/json', headers=headers), timeout=10) as response:
        crumb = json.load(response)
    headers[crumb['crumbRequestField']] = crumb['crumb']
    request = Request(JENKINS_URL + '/job/assignment-4/build', data=b'', headers=headers, method='POST')
    with session.open(request, timeout=10) as response:
        if response.status != 201:
            raise OSError(f'Jenkins returned {response.status}')


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != '/github-webhook/':
            return self.send_error(404)
        try:
            size = int(self.headers.get('Content-Length', '0'))
        except ValueError:
            return self.send_error(400)
        if size < 1 or size > MAX_EVENT_BYTES:
            return self.send_error(413)
        body = self.rfile.read(size)
        secret = (RUNTIME / 'webhook-secret').read_bytes().strip()
        signature = 'sha256=' + hmac.new(secret, body, hashlib.sha256).hexdigest()
        if not hmac.compare_digest(signature, self.headers.get('X-Hub-Signature-256', '')):
            return self.send_error(403)
        if self.headers.get('X-GitHub-Event') != 'push':
            self.send_response(204)
            self.end_headers()
            return
        try:
            data = json.loads(body)
        except (UnicodeDecodeError, json.JSONDecodeError):
            return self.send_error(400)
        if data.get('repository', {}).get('full_name') != REPO or data.get('ref') != 'refs/heads/main' or data.get('deleted'):
            self.send_response(204)
            self.end_headers()
            return
        try:
            enqueue_build()
        except (OSError, URLError):
            return self.send_error(502, 'Jenkins could not enqueue the build')
        self.send_response(202)
        self.end_headers()


if __name__ == '__main__':
    ThreadingHTTPServer(('0.0.0.0', 8081), Handler).serve_forever()
