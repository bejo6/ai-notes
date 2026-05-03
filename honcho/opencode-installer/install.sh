#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────
#  Honcho MCP Installer for Opencode
#  Tested on: Linux x86_64
#  Requires : uv, opencode, python >= 3.11
# ─────────────────────────────────────────────

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${GREEN}[+]${NC} $*"; }
warn()    { echo -e "${YELLOW}[!]${NC} $*"; }
error()   { echo -e "${RED}[x]${NC} $*"; exit 1; }
heading() { echo -e "\n${BOLD}$*${NC}"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MCP_DIR="${HOME}/.opencode/mcp/honcho"
OPENCODE_CONFIG="${HOME}/.config/opencode/opencode.json"

# ─── Cek dependencies ────────────────────────

heading "Checking dependencies..."

command -v uv      >/dev/null 2>&1 || error "uv tidak ditemukan. Install: curl -LsSf https://astral.sh/uv/install.sh | sh"
command -v opencode >/dev/null 2>&1 || error "opencode tidak ditemukan. Install dulu opencode."
command -v python3  >/dev/null 2>&1 || error "python3 tidak ditemukan."

PYTHON_VERSION=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')")
PYTHON_MAJOR=$(echo "$PYTHON_VERSION" | cut -d. -f1)
PYTHON_MINOR=$(echo "$PYTHON_VERSION" | cut -d. -f2)

if [[ "$PYTHON_MAJOR" -lt 3 ]] || [[ "$PYTHON_MAJOR" -eq 3 && "$PYTHON_MINOR" -lt 11 ]]; then
    error "Python >= 3.11 dibutuhkan. Versi saat ini: $PYTHON_VERSION"
fi

info "uv        : $(uv --version)"
info "opencode  : $(opencode --version 2>/dev/null || echo 'ok')"
info "python    : $PYTHON_VERSION"

# ─── Input dari user ─────────────────────────

heading "Configuration..."

# HONCHO_BASE_URL
DEFAULT_URL="http://honcho.local"
read -rp "$(echo -e "Honcho server URL [${DEFAULT_URL}]: ")" INPUT_URL
HONCHO_BASE_URL="${INPUT_URL:-$DEFAULT_URL}"

# HONCHO_WORKSPACE
DEFAULT_WORKSPACE="opencode"
read -rp "$(echo -e "Honcho workspace [${DEFAULT_WORKSPACE}]: ")" INPUT_WORKSPACE
HONCHO_WORKSPACE="${INPUT_WORKSPACE:-$DEFAULT_WORKSPACE}"

info "HONCHO_BASE_URL  = $HONCHO_BASE_URL"
info "HONCHO_WORKSPACE = $HONCHO_WORKSPACE"

# ─── Test koneksi ke honcho server ───────────

heading "Testing connection to Honcho server..."

HTTP_STATUS=$(curl -s -o /dev/null -w "%{http_code}" --connect-timeout 5 "${HONCHO_BASE_URL}/health" 2>/dev/null || echo "000")

if [[ "$HTTP_STATUS" == "200" ]]; then
    info "Honcho server reachable (HTTP $HTTP_STATUS)"
else
    warn "Honcho server tidak bisa dijangkau (HTTP $HTTP_STATUS) — installer tetap lanjut."
    warn "Pastikan server berjalan sebelum menggunakan MCP ini."
fi

# ─── Install MCP server files ─────────────────

heading "Installing MCP server files..."

mkdir -p "$MCP_DIR"

cp "${SCRIPT_DIR}/server.py"      "$MCP_DIR/server.py"
cp "${SCRIPT_DIR}/pyproject.toml" "$MCP_DIR/pyproject.toml"

info "Files copied to $MCP_DIR"

# ─── Install Python dependencies via uv ──────

heading "Installing Python dependencies..."

uv sync --project "$MCP_DIR" --quiet
info "Dependencies installed"

# ─── Patch opencode.json ──────────────────────

heading "Patching opencode config..."

mkdir -p "$(dirname "$OPENCODE_CONFIG")"

# Buat config kosong jika belum ada
if [[ ! -f "$OPENCODE_CONFIG" ]]; then
    echo '{}' > "$OPENCODE_CONFIG"
    info "Created new $OPENCODE_CONFIG"
fi

# Gunakan python3 untuk patch JSON secara aman (tidak merusak config yang ada)
python3 - <<PYEOF
import json, sys, os

config_path = "${OPENCODE_CONFIG}"
mcp_dir     = "${MCP_DIR}"
base_url    = "${HONCHO_BASE_URL}"
workspace   = "${HONCHO_WORKSPACE}"

with open(config_path, "r") as f:
    cfg = json.load(f)

cfg.setdefault("mcp", {})

if "honcho" in cfg["mcp"]:
    print("[!] MCP honcho sudah ada di config — update environment saja.")

cfg["mcp"]["honcho"] = {
    "type": "local",
    "command": [
        "uv",
        "run",
        "--project",
        mcp_dir,
        "python",
        os.path.join(mcp_dir, "server.py"),
    ],
    "enabled": True,
    "environment": {
        "HONCHO_BASE_URL": base_url,
        "HONCHO_WORKSPACE": workspace,
    },
}

with open(config_path, "w") as f:
    json.dump(cfg, f, indent=2)

print(f"[+] opencode.json patched: mcp.honcho configured")
PYEOF

# ─── Verifikasi ───────────────────────────────

heading "Verifying installation..."

uv run --project "$MCP_DIR" python -c "from honcho import Honcho; from mcp.server import Server; print('imports OK')"
info "MCP server imports verified"

# ─── Done ─────────────────────────────────────

echo ""
echo -e "${BOLD}${GREEN}Installation complete!${NC}"
echo ""
echo "  MCP server : $MCP_DIR/server.py"
echo "  Config     : $OPENCODE_CONFIG"
echo ""
echo "Restart opencode untuk mengaktifkan MCP honcho."
echo ""
echo "Tools tersedia:"
echo "  honcho_remember     — simpan memory project"
echo "  honcho_recall       — query memory project"
echo "  honcho_get_profile  — ringkasan cepat project"
echo "  honcho_set_project  — override nama project jika nama folder generik"
