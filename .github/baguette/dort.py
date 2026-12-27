# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileComment: Vorübergehend. Dieselben Proben in llama.cpp.
import json, urllib.request
for ids in json.load(open("/tmp/proben.json")):
    daten = json.dumps({"prompt": ids, "temperature": 0, "top_k": 1, "n_predict": 12, "return_tokens": True, "cache_prompt": False}).encode()
    a = json.load(urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:8080/completion", daten, {"Content-Type": "application/json"}), timeout=1200))
    print("LLAMA   ", a.get("tokens"), repr(a.get("content")))
