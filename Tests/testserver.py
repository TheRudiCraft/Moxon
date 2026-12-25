# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Server für LaderTests: Umleitung wie bei Hugging Face, Teilstücke, auf Wunsch Störungen.

Aufruf: testserver.py ORDNER ART. ART ist "gut", "langsam", "wacklig" (jede dritte Anfrage scheitert),
"kaputt" (immer 503) oder "ganz" (ignoriert Range). Ohne Range kommt die ganze Datei. Schreibt den Port in die erste Zeile.
"""

import http.server
import pathlib
import re
import sys
import threading
import time

ordner = pathlib.Path(sys.argv[1])
art = sys.argv[2]
zaehler = 0
sperre = threading.Lock()


class Antwort(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *_):
        pass

    def kurz(self, status, **kopf):
        self.send_response(status)
        for name, wert in kopf.items():
            self.send_header(name, wert)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        global zaehler
        if self.path.startswith("/datei/"):
            return self.kurz(302, Location=self.path.replace("/datei/", "/cdn/"))
        inhalt = (ordner / self.path.rsplit("/", 1)[1]).read_bytes()
        with sperre:
            zaehler += 1
            nummer = zaehler
        if art == "kaputt":
            return self.kurz(503)
        if art == "wacklig" and nummer % 3 == 0:
            if nummer % 2:
                return self.kurz(503)
            # Verbindung mitten im Stück abreißen lassen.
            self.send_response(206)
            self.send_header("Content-Length", "100000")
            self.end_headers()
            self.wfile.write(b"x" * 1000)
            self.close_connection = True
            return
        ganz = art == "ganz" or not self.headers["Range"]
        von, bis = 0, len(inhalt) - 1
        if not ganz:
            von, bis = map(int, re.match(r"bytes=(\d+)-(\d+)", self.headers["Range"]).groups())
        stueck = inhalt[von:bis + 1]
        time.sleep(0.3 if art == "langsam" else 0.02)
        self.send_response(200 if ganz else 206)
        self.send_header("Content-Range", f"bytes {von}-{bis}/{len(inhalt)}")
        self.send_header("Content-Length", str(len(stueck)))
        self.end_headers()
        self.wfile.write(stueck)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Antwort)
print(server.server_port, flush=True)
server.serve_forever()
