# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileComment: Vorübergehend. Rechnet das Original selbst nach und vergleicht mit llama.cpp.
import json, sys, urllib.request
import torch
from safetensors import safe_open
from tokenizers import Tokenizer

ordner = sys.argv[1]
f = safe_open(ordner + "/model.safetensors", "pt")
namen = sorted(f.keys())
print("Gewichte:", len(namen))
for n in [n for n in namen if ".layers." not in n or ".layers.0." in n][:60]:
    print(" ", n, f.get_slice(n).get_shape())
tok = Tokenizer.from_file(ordner + "/tokenizer.json")
g = lambda n: f.get_tensor(n).float()

def rms(x, w):
    return w * x * torch.rsqrt(x.pow(2).mean(-1, keepdim=True) + 1e-6)

def drehen(x, cos, sin):
    a, b = x[..., :32], x[..., 32:]
    return x * cos + torch.cat((-b, a), -1) * sin

def rechnen(ids):
    x = g("model.embed_tokens.weight")[ids]
    n = len(ids)
    winkel = torch.outer(torch.arange(n).float(), 1.0 / (10000 ** (torch.arange(0, 64, 2).float() / 64)))
    cos, sin = torch.cat((winkel, winkel), -1).cos(), torch.cat((winkel, winkel), -1).sin()
    maske = torch.full((n, n), float("-inf")).triu(1)
    for i in range(47):
        p = f"model.layers.{i}."
        h = rms(x, g(p + "input_layernorm.weight"))
        q = (h @ g(p + "self_attn.q_proj.weight").T).view(n, 20, 64).transpose(0, 1)
        k = (h @ g(p + "self_attn.k_proj.weight").T).view(n, 4, 64).transpose(0, 1)
        v = (h @ g(p + "self_attn.v_proj.weight").T).view(n, 4, 64).transpose(0, 1)
        q, k = drehen(q, cos, sin), drehen(k, cos, sin)
        k, v = k.repeat_interleave(5, 0), v.repeat_interleave(5, 0)
        a = ((q @ k.transpose(1, 2)) / 8 + maske).softmax(-1) @ v
        x = x + a.transpose(0, 1).reshape(n, 1280) @ g(p + "self_attn.o_proj.weight").T
        h = rms(x, g(p + "post_attention_layernorm.weight"))
        wert, wahl = (h @ g(p + "mlp.gate.weight").T).softmax(-1).max(-1)
        aus = torch.zeros_like(x)
        for e in wahl.unique():
            m = wahl == e
            w = lambda nr: g(p + f"mlp.experts.{int(e)}.w{nr}.weight")
            teil = torch.nn.functional.silu(h[m] @ w(1).T) * (h[m] @ w(3).T)
            aus[m] = (teil @ w(2).T) * wert[m, None]
        x = x + aus
    return rms(x, g("model.norm.weight")) @ g("lm_head.weight").T

proben = ["Die Hauptstadt von Frankreich ist", "<|im_start|>user\nWas ist die Hauptstadt von Frankreich?<|im_end|>\n<|im_start|>assistant\n<think>\n"]
ergebnis = []
with torch.inference_mode():
    for text in proben:
        ids = tok.encode(text, add_special_tokens=False).ids
        laenge = len(ids)
        for _ in range(12):
            ids.append(int(rechnen(ids)[-1].argmax()))
        print("ORIGINAL", ids[laenge:], repr(tok.decode(ids[laenge:], skip_special_tokens=False)))
        ergebnis.append(ids[:laenge])
json.dump(ergebnis, open("/tmp/proben.json", "w"))
