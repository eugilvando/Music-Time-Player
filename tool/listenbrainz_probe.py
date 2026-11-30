#!/usr/bin/env python3
"""Check what ListenBrainz returns for your own artists.

Read-only: it sends GET requests only. The user token is typed at a hidden
prompt (or read from LISTENBRAINZ_TOKEN), is sent only to api.listenbrainz.org
and is never printed or written to the report.

    python listenbrainz_probe.py                  # built-in artist sample
    python listenbrainz_probe.py artistas.txt     # one artist per line

Needs Python 3.9 or newer and no extra packages.
"""

import getpass
import json
import os
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

LB = "https://api.listenbrainz.org"
MB = "https://musicbrainz.org"
AGENT = "MusicTime/3.3 (https://github.com/eugilvando/Music-Time-Player)"
TARGET = 70
SAMPLE = [
    "Legião Urbana", "Caetano Veloso", "Gilberto Gil", "Marisa Monte",
    "Djavan", "Elis Regina", "Chico Buarque", "Skank", "Os Paralamas do Sucesso",
    "Titãs", "Marília Mendonça", "Luiz Gonzaga", "Alceu Valença",
    "Chico Science & Nação Zumbi", "Anitta", "Tim Maia", "Rita Lee",
    "Jorge Ben Jor", "Cássia Eller", "Zé Ramalho", "The Beatles", "Queen",
    "Radiohead", "Michael Jackson", "Madonna", "Coldplay", "Daft Punk",
    "Miles Davis", "Taylor Swift", "Metallica",
]


class Api:
    """One request per second per host, honouring rate limit headers."""

    def __init__(self, token, opener=urllib.request.urlopen, sleep=time.sleep):
        self.token = token
        self.opener = opener
        self.sleep = sleep
        self.next = {}

    def get(self, base, path, query=None):
        url = base + path
        if query:
            url += "?" + urllib.parse.urlencode(query, doseq=True)
        headers = {"User-Agent": AGENT, "Accept": "application/json"}
        if base == LB:
            headers["Authorization"] = "Token " + self.token
        for attempt in (1, 2):
            wait = self.next.get(base, 0) - time.monotonic()
            if wait > 0:
                self.sleep(wait)
            status, body, delay = 0, None, 1.1
            try:
                request = urllib.request.Request(url, headers=headers)
                with self.opener(request, timeout=20) as response:
                    status = response.status
                    if response.headers.get("X-RateLimit-Remaining") == "0":
                        delay = _seconds(response.headers.get("X-RateLimit-Reset-In"))
                    if status == 200:
                        body = json.loads(response.read().decode("utf-8"))
            except urllib.error.HTTPError as error:
                status = error.code
                if status in (429, 503):
                    delay = _seconds(
                        error.headers.get("X-RateLimit-Reset-In")
                        or error.headers.get("Retry-After")
                    )
            except (urllib.error.URLError, TimeoutError, OSError, ValueError):
                status = 0
            self.next[base] = time.monotonic() + delay
            if status not in (429, 503) or attempt == 2:
                return status, body
        return status, body


def _seconds(value):
    try:
        return min(max(int(value), 1), 120)
    except (TypeError, ValueError):
        return 30


def name_key(name):
    """Same identity the app uses: case and spacing ignored, accents kept."""
    return " ".join(unicodedata.normalize("NFC", name).lower().split())


def find_artist(api, name):
    """Unique exact match only, like the app. Returns (mbid, reason)."""
    escaped = name.replace("\\", "\\\\").replace('"', '\\"')
    status, body = api.get(
        MB, "/ws/2/artist/",
        {"query": 'artist:"%s"' % escaped, "fmt": "json", "limit": 10},
    )
    if status != 200 or not isinstance(body, dict):
        return None, "MusicBrainz HTTP %s" % status
    matches = [
        a for a in body.get("artists", [])
        if name_key(str(a.get("name", ""))) == name_key(name)
        and str(a.get("score")) == "100"
    ]
    if len(matches) == 1:
        return matches[0]["id"], "ok"
    return None, "nome ambíguo" if matches else "não encontrado"


def summarize(status, body, count):
    """(ok, short text) for one endpoint answer."""
    if status != 200:
        return False, "HTTP %s" % status
    try:
        number = count(body)
    except (AttributeError, KeyError, TypeError):
        return False, "formato inesperado"
    return number > 0, "%d itens" % number


def check_artist(api, name):
    mbid, reason = find_artist(api, name)
    row = {"artist": name, "mbid": mbid, "identify": reason, "results": {}}
    if not mbid:
        return row

    status, body = api.get(LB, "/1/popularity/top-recordings-for-artist/" + mbid)
    ok, text = summarize(status, body, lambda b: len(_list(b)))
    titles = []
    if ok:
        titles = [str(r.get("recording_name", "")) for r in body[:20]]
    row["results"]["top"] = {"ok": ok, "text": text, "titles": titles}

    status, body = api.get(
        LB, "/1/lb-radio/artist/" + mbid,
        {"mode": "easy", "max_similar_artists": 12,
         "max_recordings_per_artist": 1, "pop_begin": 0, "pop_end": 100},
    )
    names = []
    if status == 200 and isinstance(body, dict):
        for rows in body.values():
            if isinstance(rows, list):
                for item in rows:
                    other = item.get("similar_artist_name") if isinstance(item, dict) else None
                    found = item.get("similar_artist_mbid") if isinstance(item, dict) else None
                    if other and found != mbid and other not in names:
                        names.append(other)
    ok, text = summarize(status, body, lambda b: len(names) if isinstance(b, dict) else _bad())
    row["results"]["similar"] = {"ok": ok, "text": text, "names": names[:12]}

    status, body = api.get(LB, "/1/popularity/top-release-groups-for-artist/" + mbid)
    ok, text = summarize(status, body, lambda b: len(_list(b)))
    row["results"]["albums"] = {"ok": ok, "text": text}
    return row


def _bad():
    raise TypeError("unexpected body")


def _list(body):
    if not isinstance(body, list):
        _bad()
    return body


def check_account(api, user):
    """Personal endpoints. A 204 means the statistics are not computed yet."""
    quoted = urllib.parse.quote(user, safe="")
    checks = {}
    for period in ("all_time", "month"):
        status, body = api.get(
            LB, "/1/stats/user/%s/recordings" % quoted,
            {"range": period, "count": 25},
        )
        ok, text = summarize(status, body, lambda b: len(b["payload"]["recordings"]))
        checks["mais ouvidas (%s)" % period] = {"ok": ok, "text": text}
    status, body = api.get(
        LB, "/1/feedback/user/%s/get-feedback" % quoted,
        {"score": 1, "metadata": "true", "count": 25},
    )
    ok, text = summarize(status, body, lambda b: len(b["feedback"]))
    checks["favoritos"] = {"ok": ok or status == 200, "text": text}
    for tag in ("mpb", "rock", "sad"):
        status, body = api.get(
            LB, "/1/lb-radio/tags",
            {"tag": tag, "pop_begin": 0, "pop_end": 100, "count": 25},
        )
        ok, text = summarize(status, body, lambda b: len(_list(b)))
        sample = body[0] if ok else None
        checks["tag %s" % tag] = {
            "ok": ok, "text": text,
            "fields": sorted(sample) if isinstance(sample, dict) else [],
        }
    status, body = api.get(
        LB, "/1/metadata/lookup/",
        {"artist_name": "Queen", "recording_name": "Bohemian Rhapsody"},
    )
    found = status == 200 and isinstance(body, dict) and bool(body.get("recording_mbid"))
    checks["identificar faixa"] = {"ok": found, "text": "HTTP %s" % status}
    return checks


def report(rows, account):
    total = len(rows)
    lines = ["# Teste do ListenBrainz", ""]
    lines.append("Artistas testados: %d. Meta: %d%%." % (total, TARGET))
    lines += ["", "| Recurso | Com resultado | Cobertura |", "| --- | --- | --- |"]
    found = sum(1 for r in rows if r["mbid"])
    table = [("Artista identificado", found)]
    for key, label in (("top", "Top do artista"), ("similar", "Semelhantes"),
                       ("albums", "Álbuns")):
        table.append((label, sum(1 for r in rows if r["results"].get(key, {}).get("ok"))))
    for label, number in table:
        percent = round(100 * number / total) if total else 0
        lines.append("| %s | %d de %d | %d%% |" % (label, number, total, percent))
    lines += ["", "## Conta", ""]
    for label, check in account.items():
        lines.append("- %s: %s (%s)" % (label, "ok" if check["ok"] else "sem resultado", check["text"]))
        if check.get("fields"):
            lines.append("  - campos: " + ", ".join(check["fields"]))
    lines += ["", "## Por artista", ""]
    for row in rows:
        lines.append("### " + row["artist"])
        if not row["mbid"]:
            lines += ["- " + row["identify"], ""]
            continue
        results = row["results"]
        lines.append("- Top: %s. %s" % (results["top"]["text"], "; ".join(results["top"]["titles"][:5])))
        lines.append("- Semelhantes: %s. %s" % (results["similar"]["text"], "; ".join(results["similar"]["names"][:5])))
        lines += ["- Álbuns: " + results["albums"]["text"], ""]
    return "\n".join(lines) + "\n"


def main(argv):
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="replace")
    artists = SAMPLE
    if len(argv) > 1:
        with open(argv[1], encoding="utf-8-sig") as handle:
            artists = [line.strip() for line in handle if line.strip()][:100]
    if not artists:
        print("A lista de artistas está vazia.")
        return 1
    token = os.environ.get("LISTENBRAINZ_TOKEN") or getpass.getpass(
        "User token do ListenBrainz (não aparece na tela): "
    )
    token = token.strip()
    if not token or not token.isascii() or any(c.isspace() for c in token):
        print("Token vazio ou com caracteres inválidos.")
        return 1
    api = Api(token)
    status, body = api.get(LB, "/1/validate-token")
    if status != 200 or not isinstance(body, dict) or not body.get("valid"):
        print("O ListenBrainz não aceitou o token (HTTP %s)." % status)
        return 1
    user = body.get("user_name", "")
    rows = []
    for number, name in enumerate(artists, 1):
        print("[%d/%d] %s" % (number, len(artists), name), flush=True)
        rows.append(check_artist(api, name))
    print("Testando os dados da conta…", flush=True)
    text = report(rows, check_account(api, user))
    if token in text:
        text = text.replace(token, "***")
    with open("listenbrainz-report.md", "w", encoding="utf-8") as handle:
        handle.write(text)
    print("\nRelatório salvo em listenbrainz-report.md")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
