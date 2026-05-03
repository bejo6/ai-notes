# Honcho + Pi Agent — Catatan Eksperimen

> Tanggal: 2026-04-29

---

## Stack Overview

```
Pi Agent (coding agent)
  └── Extension: ~/.pi/agent/extensions/honcho/
        └── Honcho API (localhost:8000)
              └── LLM Modules via OmniRoute (http://172.16.30.200:20128/v1)
                    └── Round Robin: Cerebras / Nvidia / Kilocode / Groq / Gemini / dll
```

Honcho juga dipakai oleh **Hermes Agent** secara terpisah (workspace `work-s0ny`).
Pi Agent pakai workspace sendiri: `pi-dev-tools`.

---

## Honcho — Ringkasan

[Honcho](https://github.com/plastic-labs/honcho) adalah AI-native memory system berbasis PostgreSQL + pgvector (atau LanceDB).
Bukan sekedar vector store — Honcho punya pipeline lengkap:

| Module | Fungsi |
|--------|--------|
| **Deriver** | Background worker, ekstrak observasi dari message history |
| **Dialectic** | LLM-powered query engine untuk tanya tentang user/AI |
| **Summary** | Ringkas session history secara berkala |
| **Dream** | Konsolidasi memory lintas sesi (deduction + induction) |
| **Embedding** | Ubah pesan jadi vector untuk semantic search |

### Embedding Setup (eksperimen ini)

```env
EMBEDDING_VECTOR_DIMENSIONS=4096
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=nvidia/nvidia/nv-embed-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=http://172.16.30.200:20128/v1
VECTOR_STORE_TYPE=lancedb
VECTOR_STORE_DIMENSIONS=4096
```

- Model: **nv-embed-v1** (Nvidia, 4096 dim) — lebih presisi dari text-embedding-3-small (1536 dim)
- Vector store: **LanceDB** (local embedded, tidak perlu pgvector extension)

---

## OmniRoute — LLM Proxy

[OmniRoute](https://github.com/diegosouzapw/OmniRoute) dipakai sebagai proxy LLM dengan strategi **Round Robin** per module honcho.

### Combo RR per Module

| Route | Models | Notes |
|-------|--------|-------|
| `honcho-deriver` | cerebras/qwen-3-235b + nvidia/llama-3.3-nemotron-super-49b | ~93% success |
| `honcho-deriver-fb` | nvidia/deepseek-v3_1 + kilocode/openrouter/free | Fallback deriver |
| `honcho-dialectic-minimal` | groq/llama-4-scout + nvidia/minimax-m2.7 | ~39% success (log lama) |
| `honcho-dialectic-medium` | nvidia/step-3.5-flash + openrouter/free + kilocode/claude-3-haiku | ~93% success |
| `honcho-dialectic-high` | kilocode/gemini-2.5-flash-lite + nvidia/gpt-oss-120b | ~84% success |
| `honcho-dialectic-max` | cerebras/qwen-3-235b + nvidia/kimi-k2.5 | — |
| `honcho-summary` | qoder/kimi-k2 + groq/llama-3.3-70b | ~26% success (log lama) |
| `honcho-dream-deduction` | nvidia/step-3.5-flash + cerebras/qwen-3-235b | 100% success |
| `honcho-dream-induction` | nvidia/minimax-m2.7 + openrouter/free | 100% success |
| `honcho-main` | gemini-2.5-flash-lite + kr/claude-sonnet-4.5 + nvidia/qwen3-coder-480b + 2 more | Main LLM |

> **Catatan:** Statistik success rate lama (dari log retention 100k rows) tidak mencerminkan kondisi aktual.
> Data terbaru: 300 req → 290 success = **96.7% success rate**.

---

## Bug: Tool Syntax Bocor ke Chat

### Gejala
Saat Hermes Agent melakukan tool calling, muncul output seperti:
```
.... {Tools:write_file...}
```
lalu chat langsung break.

### Root Cause

Ditemukan di `~/.hermes/hermes-agent/plugins/memory/honcho/session.py` fungsi `sync_turn`:

```python
# SEBELUM FIX — semua assistant content dikirim mentah ke honcho
clean_assistant_content = sanitize_context(assistant_content or "").strip()
for chunk in self._chunk_message(clean_assistant_content, msg_limit):
    session.add_message("assistant", chunk)
```

`sanitize_context` di `agent/memory_manager.py` hanya strip `<memory-context>` tags,
**tidak strip tool call syntax**. Akibatnya:

```
Tool call terjadi → assistant content berisi {Tools:write_file...}
→ sanitize_context tidak strip itu
→ kirim ke honcho as-is
→ deriver embed → jadi observation
→ inject ke context turn berikutnya
→ model reproduce tool syntax di output
```

### Fix (2 file)

**1. `~/.hermes/hermes-agent/agent/memory_manager.py`**

Tambah 3 regex baru di `sanitize_context`:

```python
# Strip tool call/result syntax
_TOOL_CALL_JSON_RE = re.compile(r'\{\s*["\']?[Tt]ools?["\']?\s*:.*?\}', re.DOTALL)
_TOOL_CALL_BLOCK_RE = re.compile(r'<\s*tool_call[^>]*>[\s\S]*?</\s*tool_call\s*>', re.IGNORECASE)
_TOOL_RESULT_BLOCK_RE = re.compile(r'<\s*tool_result[^>]*>[\s\S]*?</\s*tool_result\s*>', re.IGNORECASE)

def sanitize_context(text: str) -> str:
    """Strip fence tags, injected context blocks, system notes, and tool syntax."""
    text = _INTERNAL_CONTEXT_RE.sub('', text)
    text = _INTERNAL_NOTE_RE.sub('', text)
    text = _FENCE_TAG_RE.sub('', text)
    text = _TOOL_CALL_BLOCK_RE.sub('', text)
    text = _TOOL_RESULT_BLOCK_RE.sub('', text)
    text = _TOOL_CALL_JSON_RE.sub('', text)
    return text
```

**2. `~/.hermes/hermes-agent/plugins/memory/honcho/__init__.py`**

Guard di `sync_turn` — skip kirim ke honcho kalau content kosong setelah sanitize:

```python
# Hanya save assistant content kalau ada prose (bukan tool-only turn)
if clean_assistant_content:
    for chunk in self._chunk_message(clean_assistant_content, msg_limit):
        session.add_message("assistant", chunk)
```

Backup tersedia di `.bak` masing-masing file.

> **Status:** Fix applied, belum di-upstream ke NousResearch/hermes-agent (latest: v2026.4.23).

---

## Integrasi Honcho dengan Pi Agent ⭐

### Arsitektur

```
Pi Agent turn
  │
  ├─ session_start
  │    └── init honcho session + prefetch memory (background)
  │
  ├─ before_agent_start
  │    └── inject memory ke system prompt:
  │         - user representation (long-term)
  │         - peer card (key facts)
  │
  ├─ [agent jalan normal — tool calls, responses, dll]
  │
  └─ agent_end
       └── save user + assistant turn ke honcho (async, non-blocking)
            └── kick off prefetch untuk turn berikutnya
```

### File Extension

```
~/.pi/agent/extensions/honcho/
├── index.ts       # Extension utama
└── config.json    # Konfigurasi
```

### Config (`config.json`)

```json
{
  "baseUrl": "http://localhost:8000",
  "workspace": "pi-dev-tools",
  "userPeer": "rocky",
  "aiPeer": "pi-agent",
  "dialecticReasoningLevel": "low",
  "dialecticMaxChars": 800,
  "messageMaxChars": 25000,
  "enabled": true
}
```

### Cara Kerja Detail

#### 1. Init Session (`session_start`)

```typescript
// Derive session ID dari session file Pi
sessionId = `pi-${base}`.replace(/[^a-zA-Z0-9_-]/g, "-").slice(0, 64);

// Ensure workspace + peers + session ada di honcho
await client.ensureWorkspace();
await client.ensurePeer(cfg.userPeer);
await client.ensurePeer(cfg.aiPeer);
await client.ensureSession(sessionId, cfg.userPeer, cfg.aiPeer);
```

Format attach peers ke session (fix dari 422 error):
```json
// SALAH — array
[{ "peer_id": "rocky", "observe_me": true }]

// BENAR — object map (sesuai OpenAPI spec honcho v3)
{ "rocky": { "observe_me": true, "observe_others": true } }
```

#### 2. Prefetch Memory (background)

```typescript
// Parallel fetch: representation + peer card
const [repr, card] = await Promise.all([
  client.getPeerRepresentation(cfg.aiPeer, cfg.userPeer),
  client.getPeerCard(cfg.userPeer),
]);
```

#### 3. Inject ke System Prompt (`before_agent_start`)

```typescript
const memoryBlock = [
  "<honcho-memory>",
  "[System note: recalled memory context from Honcho. NOT new user input.]",
  prefetchedContext,   // representation + peer card
  "</honcho-memory>",
].join("\n");

return { systemPrompt: event.systemPrompt + "\n\n" + memoryBlock };
```

#### 4. Save Turn (`agent_end`)

```typescript
// Strip tool syntax sebelum kirim ke honcho
const cleanUser = sanitizeForHoncho(userText, cfg.messageMaxChars);
const cleanAssistant = sanitizeForHoncho(assistantText, cfg.messageMaxChars);

// Fire-and-forget async
await client.addMessages(sessionId, [
  { peer_id: cfg.userPeer, content: cleanUser },
  { peer_id: cfg.aiPeer, content: cleanAssistant },
]);
```

### Commands Pi

| Command | Fungsi |
|---------|--------|
| `/honcho-status` | Lihat session ID + status memory |
| `/honcho-ask <pertanyaan>` | Dialectic query langsung ke honcho |
| `/honcho-refresh` | Force refresh memory context |

### Honcho API Endpoints yang Dipakai

| Method | Endpoint | Fungsi |
|--------|----------|--------|
| `POST` | `/v3/workspaces` | Create/ensure workspace |
| `POST` | `/v3/workspaces/{ws}/peers` | Create/ensure peer |
| `POST` | `/v3/workspaces/{ws}/sessions` | Create/ensure session |
| `POST` | `/v3/workspaces/{ws}/sessions/{s}/peers` | Attach peers ke session |
| `POST` | `/v3/workspaces/{ws}/sessions/{s}/messages` | Save messages |
| `GET`  | `/v3/workspaces/{ws}/peers/{p}/card` | Get peer card (key facts) |
| `POST` | `/v3/workspaces/{ws}/peers/{p}/representation` | Get peer representation |
| `POST` | `/v3/workspaces/{ws}/peers/{p}/chat` | Dialectic query |

### Init Log (sukses)

```
POST /v3/workspaces                          → 200 (already exists)
POST /v3/workspaces/pi-dev-tools/peers       → 200 (rocky)
POST /v3/workspaces/pi-dev-tools/peers       → 200 (pi-agent)
POST /v3/workspaces/pi-dev-tools/sessions    → 201 (new session)
POST .../sessions/{id}/peers                 → 200 (peers attached)
GET  .../peers/rocky/card                    → 200
POST .../peers/pi-agent/representation       → 200
```

---

## Perbedaan Integrasi: Hermes vs Pi

| Aspek | Hermes Agent | Pi Agent |
|-------|-------------|----------|
| Integrasi | Built-in plugin (`plugins/memory/honcho/`) | Extension TypeScript (`~/.pi/agent/extensions/honcho/`) |
| Config | `~/.hermes/honcho.json` | `~/.pi/agent/extensions/honcho/config.json` |
| Workspace | `work-s0ny` | `pi-dev-tools` |
| Memory inject | Via `context()` API + session history | Via `before_agent_start` event → system prompt |
| Save messages | `sync_turn()` async background thread | `agent_end` event → fire-and-forget fetch |
| Dialectic | Per-turn prefetch + cadence config | On-demand via `/honcho-ask` command |
| Tool message filter | Fix manual (patch lokal) | Built-in di `sanitizeForHoncho()` |

---

## Catatan & Next Steps

- [ ] Test save messages (`POST .../messages`) muncul di log setelah chat
- [ ] Monitor apakah deriver mulai proses observations dari Pi sessions
- [ ] Pertimbangkan aktifkan dialectic prefetch per-turn (saat ini hanya representation + card)
- [ ] Buka issue ke NousResearch/hermes-agent untuk fix tool message filter upstream
