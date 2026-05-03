# Honcho + Opencode — Integrasi MCP & Setup yang Benar

> Tanggal: 2026-05-03

---

## Stack Overview

```
Opencode (coding agent CLI)
  └── MCP Server: ~/.opencode/mcp/honcho/server.py
        └── Honcho API (http://honcho.local)
              └── Workspace: "opencode"
                    └── Peer per project (auto dari nama folder)
```

---

## Arsitektur Honcho v3

Honcho punya 4 primitif storage:

```
Workspace
├── Peers    → entity yang punya memory (project, user, agent)
└── Sessions → thread interaksi antar peers
      └── Messages → data yang masuk, di-reason di background
```

| Primitif | Fungsi | Analogi |
|----------|--------|---------|
| **Workspace** | Isolasi top-level | Tenant / environment |
| **Peer** | Entity yang punya representasi/memory | "Profil" project |
| **Session** | Thread percakapan dengan batas waktu | Chat session |
| **Messages** | Data input yang trigger reasoning | Log aktivitas |

### Kapan pakai Workspace berbeda?

Workspace berbeda cocok untuk:
- Beda aplikasi (opencode vs hermes vs pi-agent)
- Beda environment (dev vs prod)
- Beda tim

**Bukan** untuk beda project dalam satu aplikasi — gunakan Peer berbeda untuk itu.

---

## Setup MCP Honcho di Opencode

### 1. Struktur file

```
~/.opencode/
├── mcp/
│   └── honcho/
│       ├── server.py       ← MCP server
│       ├── pyproject.toml  ← dependencies
│       ├── uv.lock
│       └── .venv/          ← auto-created oleh uv
└── package.json
```

### 2. `pyproject.toml`

```toml
[project]
name = "honcho-mcp"
version = "0.1.0"
requires-python = ">=3.11"
dependencies = [
    "honcho-ai>=2.1.1",
    "mcp>=1.0.0",
]
```

### 3. Registrasi di `~/.config/opencode/opencode.json`

```json
"mcp": {
  "honcho": {
    "type": "local",
    "command": [
      "uv",
      "run",
      "--project",
      "/home/rocky/.opencode/mcp/honcho",
      "python",
      "/home/rocky/.opencode/mcp/honcho/server.py"
    ],
    "enabled": true,
    "environment": {
      "HONCHO_BASE_URL": "http://honcho.local",
      "HONCHO_WORKSPACE": "opencode"
    }
  }
}
```

> **Penting:** `HONCHO_WORKSPACE` harus generik (`"opencode"`), bukan nama project spesifik.
> Pemisahan per project dilakukan via **Peer ID**, bukan workspace.

---

## Cara Kerja Memory per Project

`server.py` otomatis menggunakan nama folder aktif sebagai Peer ID:

```python
HONCHO_PROJECT = os.environ.get("HONCHO_PROJECT", os.path.basename(os.getcwd()))
```

Contoh:
- Buka opencode di `/home/rocky/Project/katering-app/` → peer ID = `katering-app`
- Buka opencode di `/home/rocky/Project/toyota/` → peer ID = `toyota`

Memory tiap project **terpisah** karena peer berbeda, tapi tetap dalam satu workspace `opencode`.

---

## Tools yang Tersedia

| Tool | Fungsi |
|------|--------|
| `honcho_remember` | Simpan konteks/keputusan ke long-term memory |
| `honcho_recall` | Query memory project saat ini |
| `honcho_get_profile` | Ringkasan cepat project (lebih cepat dari recall) |
| `honcho_set_project` | Override peer ID jika nama folder tidak representatif |

### `honcho_set_project` — kapan dipakai?

Jika nama folder generik atau tidak mencerminkan project:

```
# Folder: /home/rocky/Project/src/
# Nama folder "src" tidak representatif

→ Ketik di chat opencode: "set project ke katering-app"
→ AI akan panggil honcho_set_project("katering-app")
→ Memory sesi ini pakai peer "katering-app"
```

Override berlaku selama proses MCP server berjalan (satu sesi opencode).

---

## Alur Memory yang Benar

### Menyimpan memory

AI akan otomatis panggil `honcho_remember` setelah:
- Menyelesaikan pekerjaan signifikan
- Membuat keputusan arsitektur
- Menemukan fakta penting tentang codebase

Bisa juga diminta manual:
```
"simpan ke memory bahwa project ini pakai PostgreSQL + Prisma"
```

### Membaca memory

Di awal sesi baru, minta AI recall konteks:
```
"recall apa yang kamu ingat tentang project ini"
"apa keputusan arsitektur terakhir di project ini?"
```

Atau gunakan profile untuk overview cepat:
```
"get profile project ini"
```

---

## Troubleshooting

### MCP server tidak jalan

```bash
# Test manual
cd ~/.opencode/mcp/honcho
uv run python server.py
```

### Honcho server tidak bisa diakses

```bash
curl http://honcho.local/health
# Expected: {"status":"ok"}
```

### Memory tercampur antar project

Pastikan:
1. `HONCHO_WORKSPACE` di config = `"opencode"` (bukan nama project)
2. Opencode dibuka dari folder project yang benar
3. Jika nama folder generik, gunakan `honcho_set_project` di awal sesi

### Cek peer ID aktif

Tanya AI di opencode:
```
"project honcho aktif sekarang apa?"
```

---

## Catatan Tambahan

- Memory di honcho bersifat **persistent** — tidak hilang saat opencode ditutup
- Honcho melakukan reasoning di background setelah menerima messages — tidak real-time
- `honcho_recall` menggunakan LLM query (dialectic), lebih lambat tapi lebih kaya konteks
- `honcho_get_profile` lebih cepat karena query representasi yang sudah di-consolidate
