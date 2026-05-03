# AI Notes

Kumpulan catatan, panduan, dan referensi seputar penggunaan AI — mulai dari konfigurasi infrastruktur, pemilihan model, hingga integrasi ke aplikasi.

Semua dokumen ditulis dalam Bahasa Indonesia.

---

## Daftar Isi

### Honcho

Honcho adalah infrastruktur untuk membangun AI agent dengan memori dan social cognition.

| Dokumen | Deskripsi |
|---|---|
| [Panduan Lengkap Konfigurasi Honcho](honcho/honcho-panduan-konfigurasi.md) | Penjelasan detail semua settingan Honcho — embedding, LLM provider, Deriver, Dialectic, Dream, Summary, Peer Card, Webhook, Monitoring, Cache, Vector Store — lengkap dengan contoh case |
| [Rekomendasi Model NVIDIA NIM untuk Honcho](honcho/honcho-rekomendasi-model-nvidia-nim.md) | Saran pemilihan free model dari NVIDIA NIM berdasarkan kebutuhan tiap komponen Honcho, lengkap dengan spesifikasi dan contoh konfigurasi |
| [Honcho + Pi Agent — Catatan Eksperimen](honcho/honcho-pi-integration.md) | Catatan integrasi Honcho dengan Pi Agent, stack overview, dan eksperimen konfigurasi |
| [Honcho + Opencode — Integrasi MCP & Setup](honcho/honcho-opencode-integration.md) | Panduan lengkap integrasi Honcho sebagai MCP server di Opencode — arsitektur, setup, tools, dan troubleshooting |

### Opencode Installer

| File | Deskripsi |
|---|---|
| [install.sh](honcho/opencode-installer/install.sh) | Installer otomatis untuk integrasi Honcho MCP di Opencode — cek dependencies, input konfigurasi, patch `opencode.json`, install Python dependencies via uv |
| [server.py](honcho/opencode-installer/server.py) | MCP server Honcho untuk Opencode |
| [pyproject.toml](honcho/opencode-installer/pyproject.toml) | Dependencies MCP server (`honcho-ai`, `mcp`) |
