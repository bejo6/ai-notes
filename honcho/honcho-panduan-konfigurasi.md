# Panduan Lengkap Konfigurasi Honcho

## Embedding Model — Apa dan Kenapa Penting?

### Apa itu Embedding?

Embedding adalah proses mengubah teks menjadi **vector numerik** (deretan angka). Tujuannya agar komputer bisa mengukur "seberapa mirip" dua teks secara makna, bukan hanya exact keyword.

Contoh sederhana:
- "saya suka kopi" → `[0.12, 0.87, 0.34, ...]`
- "saya penggemar espresso" → `[0.11, 0.85, 0.36, ...]` ← mirip!
- "cuaca hari ini cerah" → `[0.91, 0.02, 0.67, ...]` ← jauh berbeda

### Bagaimana Honcho Menggunakan Embedding?

Honcho menyimpan memori jangka panjang tentang user dalam bentuk **observasi**. Observasi ini di-embed dan disimpan di vector database (pgvector).

**Alur lengkapnya:**

```
User kirim pesan
       ↓
Deriver Agent proses pesan
       ↓
Ekstrak observasi (fakta, preferensi, kebiasaan user)
       ↓
Observasi di-embed → disimpan sebagai vector di pgvector
```

Ketika ada query ke Dialectic API:

```
Query masuk ke /peers/{peer_id}/chat
       ↓
Query di-embed juga
       ↓
Cari vector yang paling mirip di pgvector (semantic search)
       ↓
Observasi relevan di-inject sebagai konteks ke LLM
       ↓
LLM jawab dengan konteks yang tepat
```

### Contoh Case Nyata

**Skenario:** Aplikasi asisten personal berbasis Honcho.

Bulan Januari, user pernah bilang:
> "Saya alergi kacang dan tidak suka makanan pedas"

Deriver menyimpan dua observasi:
- `"user memiliki alergi kacang"`
- `"user tidak suka makanan pedas"`

Keduanya di-embed dan disimpan.

---

Bulan Maret, agent tanya ke Dialectic:
> "Rekomendasikan menu makan siang untuk user ini"

Query itu di-embed → vector-nya semantically dekat dengan observasi alergi dan preferensi makanan → kedua observasi itu muncul sebagai konteks → LLM tahu harus hindari kacang dan makanan pedas.

Tanpa embedding, Honcho harus scan semua history dari Januari — tidak scalable.

---

### Kenapa Penting untuk Long-Term?

Semakin lama aplikasi berjalan, semakin banyak observasi yang terakumulasi. Di sinilah kualitas embedding model sangat berpengaruh:

| Kondisi | Dampak |
|---|---|
| Embedding model buruk | Vector space tidak bermakna, search tidak akurat |
| Recall tidak akurat | Observasi relevan tidak ketemu, LLM tidak punya konteks yang tepat |
| Terlalu banyak noise | Observasi tidak relevan ikut masuk, jawaban LLM jadi melenceng |
| Noise tinggi | Biaya token membengkak karena konteks membengkak |

Kualitas embedding model = kualitas "mesin pencari memori" Honcho. Makin bagus modelnya, makin presisi Honcho bisa recall informasi tentang user dari ribuan observasi.

---

### Konfigurasi Embedding di Honcho

```env
# Aktifkan embedding pada messages
EMBED_MESSAGES=true

# Dimensi vector — HARUS cocok dengan model yang dipakai
# Ganti model = wajib sesuaikan ini = perlu reset DB jika ada data lama
EMBEDDING_VECTOR_DIMENSIONS=1536

# Batas token per teks — teks lebih panjang akan di-chunk otomatis
EMBEDDING_MAX_INPUT_TOKENS=8192

# Batas total token per batch request ke embedding API
EMBEDDING_MAX_TOKENS_PER_REQUEST=300000

# Provider dan model embedding
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=text-embedding-3-small
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://api.openai.com/v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__API_KEY_ENV=OPENAI_API_KEY
```

> **Catatan:** `EMBEDDING_MODEL_CONFIG` terpisah dari `MODEL_CONFIG` (LLM utama). Artinya kamu bisa pakai provider berbeda untuk embedding dan untuk chat/reasoning.

---

### Pilihan Model Embedding

Model embedding **bukan** model chat/instruct biasa. Tugasnya khusus: mengubah teks jadi vector.

| Model | Provider | Dimensi | Catatan |
|---|---|---|---|
| `text-embedding-3-small` | OpenAI | 1536 | Default Honcho, bagus dan murah |
| `text-embedding-3-large` | OpenAI | 3072 | Lebih akurat, lebih mahal |
| `nvidia/nv-embedqa-e5-v5` | NVIDIA NIM | 1024 | Free tier tersedia |
| `nvidia/llama-3.2-nv-embedqa-1b-v2` | NVIDIA NIM | 1024 | Free tier tersedia |
| `nomic-embed-text` | Ollama (lokal) | 768 | Gratis, bisa self-host |

> **Perhatian dimensi:** Kalau ganti model embedding dengan dimensi berbeda dari yang sudah ada di DB, semua vector lama harus di-drop dan di-regenerate ulang. Pilih model dari awal dengan cermat.

---

## LLM Provider — Otak Utama Honcho

### Apa itu LLM Provider di Honcho?

LLM Provider adalah konfigurasi model bahasa yang dipakai Honcho untuk **berpikir** — mengekstrak memori, menjawab pertanyaan, merangkum percakapan, dan mengkonsolidasi pengetahuan. Tanpa ini, Honcho tidak bisa jalan sama sekali.

Honcho mendukung tiga transport (provider):
- `openai` — OpenAI dan semua API yang OpenAI-compatible
- `anthropic` — Anthropic Claude
- `gemini` — Google Gemini

### Empat Komponen yang Pakai LLM

| Komponen | Tugas | Kebutuhan Model |
|---|---|---|
| **Deriver** | Baca pesan → ekstrak observasi/fakta tentang user | Wajib support tool calling |
| **Dialectic** | Jawab query dengan konteks memori user | Wajib support tool calling |
| **Summary** | Rangkum session history secara berkala | Cukup model ringan |
| **Dream** | Konsolidasi & bersihkan memori yang redundan | Butuh reasoning yang baik |

### Bagaimana Honcho Menggunakan LLM?

**Alur Deriver (pembentuk memori):**

```
User: "Saya kerja sebagai developer, suka Python, benci meeting panjang"
       ↓
Deriver kirim pesan ke LLM dengan tools: create_observations, update_peer_card
       ↓
LLM panggil tool → simpan observasi:
  - "user adalah software developer"
  - "user menyukai Python"
  - "user tidak suka meeting yang panjang"
       ↓
Observasi disimpan di DB + di-embed ke vector store
```

**Alur Dialectic (penjawab query):**

```
Agent tanya: "Apa yang kamu tahu tentang preferensi kerja user ini?"
       ↓
Dialectic kirim query ke LLM dengan tools: search_memory, get_peer_card, dll
       ↓
LLM pakai tools untuk cari observasi relevan dari vector store
       ↓
LLM susun jawaban berdasarkan memori yang ditemukan:
  "User adalah developer yang suka Python dan tidak suka meeting panjang"
```

### Contoh Case Nyata

**Skenario:** Aplikasi productivity assistant.

Minggu pertama, user aktif ngobrol:
> "Saya biasanya mulai kerja jam 9 pagi, paling produktif di pagi hari"
> "Saya pakai Mac, tidak suka Windows"
> "Deadline project saya akhir bulan ini"

Deriver (via LLM) ekstrak dan simpan semua itu sebagai observasi.

---

Dua minggu kemudian, agent perlu buat reminder:
> Dialectic dipanggil: "Kapan waktu terbaik untuk kirim notifikasi ke user ini?"

LLM di Dialectic pakai `search_memory` → temukan observasi "produktif di pagi hari, mulai kerja jam 9" → jawab: "Kirim notifikasi jam 9-11 pagi".

Semua ini terjadi otomatis karena LLM yang "membaca" dan "mengingat" lewat tools.

---

### Memahami `MODEL_CONFIG` vs `MODEL_CONFIG__OVERRIDES`

**`MODEL_CONFIG`** = konfigurasi model global, berlaku untuk semua komponen kalau tidak ada override spesifik.

**`MODEL_CONFIG__OVERRIDES`** = modifikasi cara akses model yang *sama* — bukan ganti model, tapi ganti endpoint atau API key. Ini yang dipakai untuk OpenAI-compatible providers seperti NVIDIA NIM, Ollama, vLLM, LiteLLM, OpenRouter.

```
MODEL_CONFIG__TRANSPORT=openai        ← pakai OpenAI SDK
MODEL_CONFIG__MODEL=llama-3.3-70b    ← nama modelnya
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1  ← tapi endpoint-nya NVIDIA
MODEL_CONFIG__OVERRIDES__API_KEY_ENV=NVIDIA_API_KEY                    ← dengan key NVIDIA
```

Analoginya: transport = "bahasa yang dipakai", overrides = "alamat tujuannya".

**`FALLBACK`** berbeda — ini model *cadangan* kalau model utama gagal:

```env
DERIVER_MODEL_CONFIG__FALLBACK__MODEL=llama-3.1-8b-instruct
DERIVER_MODEL_CONFIG__FALLBACK__TRANSPORT=openai
```

| | OVERRIDES | FALLBACK |
|---|---|---|
| Fungsi | Kustomisasi akses model yang sama | Model cadangan jika utama gagal |
| Model berubah? | Tidak | Ya, ganti ke model lain |
| Kapan aktif? | Selalu | Hanya saat model utama error |

### Hierarki Konfigurasi

Honcho punya hierarki override dari global ke spesifik:

```
MODEL_CONFIG (global, semua komponen)
    ↓ bisa di-override oleh
DERIVER_MODEL_CONFIG
SUMMARY_MODEL_CONFIG
DREAM_DEDUCTION_MODEL_CONFIG
DREAM_INDUCTION_MODEL_CONFIG
DIALECTIC_LEVELS__{level}__MODEL_CONFIG
    ↓ masing-masing bisa punya
__OVERRIDES__BASE_URL
__OVERRIDES__API_KEY_ENV
    ↓ dan masing-masing bisa punya
__FALLBACK__MODEL
__FALLBACK__TRANSPORT
```

### Konfigurasi LLM Provider di Honcho

**Setup paling sederhana — semua komponen pakai satu model:**

```env
MODEL_CONFIG__TRANSPORT=openai
MODEL_CONFIG__MODEL=llama-3.3-70b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
LLM_OPENAI_API_KEY=nvapi-xxxx
```

**Setup optimal — tiap komponen pakai model sesuai kebutuhan:**

```env
# Deriver — butuh tool calling solid, pakai model yang proven
DERIVER_MODEL_CONFIG__TRANSPORT=openai
DERIVER_MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DERIVER_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Summary — tugas sederhana merangkum teks, model kecil cukup, hemat biaya
SUMMARY_MODEL_CONFIG__TRANSPORT=openai
SUMMARY_MODEL_CONFIG__MODEL=meta/llama-3.1-8b-instruct
SUMMARY_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Dialectic level max — butuh reasoning terkuat
DIALECTIC_LEVELS__max__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__max__MODEL_CONFIG__MODEL=nvidia/llama-3.1-nemotron-ultra-253b-v1
DIALECTIC_LEVELS__max__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Dream — konsolidasi memori, butuh reasoning yang baik
DREAM_DEDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_DEDUCTION_MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DREAM_DEDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DREAM_INDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_INDUCTION_MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DREAM_INDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```

**Rekomendasi model per komponen (NVIDIA NIM free tier):**

| Komponen | Model | Alasan |
|---|---|---|
| Deriver | `meta/llama-3.3-70b-instruct` | Tool calling solid, ekstraksi observasi akurat |
| Summary | `meta/llama-3.1-8b-instruct` | Cukup untuk summarization, hemat biaya |
| Dialectic minimal/low | `meta/llama-3.1-8b-instruct` | Cepat, murah, cukup untuk query sederhana |
| Dialectic medium/high | `meta/llama-3.3-70b-instruct` | Balance kualitas dan biaya |
| Dialectic max | `nvidia/llama-3.1-nemotron-ultra-253b-v1` | Reasoning terkuat untuk query kompleks |
| Dream deduction | `meta/llama-3.3-70b-instruct` | Reasoning baik untuk deduksi fakta |
| Dream induction | `meta/llama-3.3-70b-instruct` | Reasoning baik untuk temukan pola |

### Boleh Gonta-Ganti Model?

Secara teknis **boleh** — LLM tidak menyimpan state di DB seperti embedding, jadi ganti model tidak merusak data.

Tapi ada dampak kualitas yang perlu dipertimbangkan:

| Kondisi | Dampak |
|---|---|
| Sering ganti model Deriver | Gaya ekstraksi observasi tidak konsisten — model berbeda punya "sudut pandang" berbeda dalam membaca percakapan |
| Ganti ke model lemah tool calling | Deriver/Dialectic bisa gagal memanggil tools, observasi tidak tersimpan |
| Konsisten satu model | Kualitas memori seragam, behavior Honcho predictable dan stabil |
| Ganti model Dialectic saja | Relatif aman — hanya mempengaruhi cara menjawab, bukan cara menyimpan memori |

**Kesimpulan:** Komponen yang paling sensitif terhadap pergantian model adalah **Deriver** — karena dia yang membentuk memori. Kalau Deriver sering ganti model, "karakter" observasi yang tersimpan jadi tidak seragam dari waktu ke waktu.

Untuk **Summary** dan **Dialectic**, pergantian model lebih aman dan tidak berdampak permanen ke data.

### Syarat Wajib: Tool Calling

Tidak semua model bisa dipakai di Honcho. Model untuk **Deriver** dan **Dialectic** wajib mendukung **tool calling (function calling)** — karena kedua komponen ini bekerja dengan memanggil tools untuk baca/tulis memori.

Model yang tidak support tool calling akan gagal saat runtime. Pastikan model yang dipilih sudah support fitur ini sebelum dipakai.

### Cara Test Apakah Model Support Tool Calling

Sebelum pasang model ke Honcho, test dulu dengan script sederhana berikut. Script ini mengirim satu tool definition ke model dan cek apakah model mau memanggilnya.

**Script test (Python):**

```python
from openai import OpenAI

client = OpenAI(
    api_key="API_KEY_KAMU",
    base_url="BASE_URL_KAMU",  # misal: https://integrate.api.nvidia.com/v1
)

tools = [
    {
        "type": "function",
        "function": {
            "name": "simpan_fakta",
            "description": "Simpan fakta tentang user",
            "parameters": {
                "type": "object",
                "properties": {
                    "fakta": {
                        "type": "string",
                        "description": "Fakta yang ingin disimpan"
                    }
                },
                "required": ["fakta"]
            }
        }
    }
]

response = client.chat.completions.create(
    model="NAMA_MODEL_KAMU",  # misal: meta/llama-3.3-70b-instruct
    messages=[
        {"role": "user", "content": "Nama saya Budi dan saya suka kopi. Simpan fakta ini."}
    ],
    tools=tools,
    tool_choice="auto",
)

message = response.choices[0].message

if message.tool_calls:
    print("✅ Model SUPPORT tool calling")
    for tc in message.tool_calls:
        print(f"   Tool dipanggil: {tc.function.name}")
        print(f"   Arguments: {tc.function.arguments}")
else:
    print("❌ Model TIDAK support tool calling")
    print(f"   Response biasa: {message.content}")
```

**Cara jalankan:**

```bash
pip install openai
python test_tool_calling.py
```

**Contoh output kalau BERHASIL:**

```
✅ Model SUPPORT tool calling
   Tool dipanggil: simpan_fakta
   Arguments: {"fakta": "Nama user adalah Budi dan dia suka kopi"}
```

**Contoh output kalau GAGAL:**

```
❌ Model TIDAK support tool calling
   Response biasa: Baik, saya akan mencatat bahwa nama Anda Budi dan Anda suka kopi.
```

Model yang gagal akan menjawab dengan teks biasa alih-alih memanggil tool — artinya model itu tidak bisa dipakai untuk Deriver dan Dialectic di Honcho.

> **Tips:** Beberapa model support tool calling tapi implementasinya tidak konsisten — kadang memanggil tool, kadang tidak. Coba test beberapa kali dengan prompt berbeda untuk pastikan model reliabel sebelum dipakai di production.

---

## LLM Configuration — Tuning Parameter Model

### Parameter Global

Ada tiga parameter yang bersifat **global** — berlaku untuk semua komponen dan tidak bisa di-override per komponen:

```env
LLM_DEFAULT_MAX_TOKENS=2500       # Batas token output default untuk semua model
LLM_MAX_TOOL_OUTPUT_CHARS=10000   # Batas karakter hasil tool yang dikembalikan ke LLM
LLM_MAX_MESSAGE_CONTENT_CHARS=2000 # Batas karakter per message dalam tool results
```

**`LLM_DEFAULT_MAX_TOKENS`** — berapa token maksimal yang boleh dihasilkan model dalam satu response. Kalau model dipotong di tengah-tengah, naikkan nilai ini.

**`LLM_MAX_TOOL_OUTPUT_CHARS`** — ketika LLM memanggil tool (misal `search_memory`) dan tool mengembalikan hasil, hasil itu dipotong di angka ini sebelum dikembalikan ke LLM. Mencegah tool result yang terlalu panjang memenuhi context window.

**`LLM_MAX_MESSAGE_CONTENT_CHARS`** — batas karakter per message yang dimasukkan ke dalam tool results. Berkaitan erat dengan `LLM_MAX_TOOL_OUTPUT_CHARS`.

---

### Parameter Per Komponen

Selain global, setiap komponen bisa punya tuning parameter sendiri via `MODEL_CONFIG__*`. Parameter yang tersedia:

| Parameter | Env var suffix | Keterangan |
|---|---|---|
| `temperature` | `__TEMPERATURE` | Kreativitas/randomness output (0.0 = deterministik, 1.0 = kreatif) |
| `max_output_tokens` | `__MAX_OUTPUT_TOKENS` | Override max token untuk komponen ini saja |
| `top_p` | `__TOP_P` | Nucleus sampling — alternatif temperature |
| `top_k` | `__TOP_K` | Batasi pilihan token ke K teratas |
| `frequency_penalty` | `__FREQUENCY_PENALTY` | Kurangi pengulangan kata |
| `presence_penalty` | `__PRESENCE_PENALTY` | Dorong topik baru |
| `seed` | `__SEED` | Untuk output yang reproducible |
| `thinking_effort` | `__THINKING_EFFORT` | Level reasoning: `none/minimal/low/medium/high/max` |
| `thinking_budget_tokens` | `__THINKING_BUDGET_TOKENS` | Budget token untuk reasoning (Anthropic/Gemini) |
| `stop_sequences` | `__STOP_SEQUENCES` | Token/string yang menghentikan generasi |

Contoh set per komponen:

```env
# Deriver — temperature rendah agar ekstraksi fakta konsisten
DERIVER_MODEL_CONFIG__TEMPERATURE=0.1
DERIVER_MODEL_CONFIG__MAX_OUTPUT_TOKENS=4096

# Summary — cukup ringkas, batasi output
SUMMARY_MODEL_CONFIG__TEMPERATURE=0.3
SUMMARY_MODEL_CONFIG__MAX_OUTPUT_TOKENS=1000

# Dialectic level max — beri ruang reasoning lebih
DIALECTIC_LEVELS__max__MODEL_CONFIG__TEMPERATURE=0.7
DIALECTIC_LEVELS__max__MODEL_CONFIG__MAX_OUTPUT_TOKENS=8192
DIALECTIC_LEVELS__max__MODEL_CONFIG__THINKING_EFFORT=high

# Dream — konsolidasi memori, butuh konsistensi
DREAM_DEDUCTION_MODEL_CONFIG__TEMPERATURE=0.2
DREAM_INDUCTION_MODEL_CONFIG__TEMPERATURE=0.2
```

---

### Local vs Cloud: Pendekatan Tuning yang Berbeda

**Local (Ollama, vLLM — GPU VRAM terbatas):**

VRAM adalah bottleneck utama. Harus experiment karena setiap setup hardware berbeda.

Yang paling berpengaruh ke VRAM:
- **Pilihan model itu sendiri** — ini yang paling kritis. Model 7B vs 13B vs 70B perbedaan VRAM-nya drastis
- **`max_output_tokens`** — token output makan memori saat generate, kurangi kalau VRAM mepet
- **Quantization model** (Q4, Q8, dll) — ini di level Ollama/vLLM, bukan di Honcho

Parameter seperti `temperature`, `top_p`, `top_k` pengaruhnya kecil ke VRAM tapi mempengaruhi kualitas output — bisa di-tune setelah model bisa jalan stabil.

Pendekatan yang disarankan:
1. Pastikan model bisa load dulu (pilih ukuran yang muat di VRAM)
2. Test tool calling (lihat section sebelumnya)
3. Baru tune `temperature` dan parameter lain sesuai kebutuhan

**Cloud (NVIDIA NIM, OpenRouter, Together, Fireworks, dll):**

VRAM bukan urusan kamu — itu urusan provider. Tidak perlu experiment hardware.

Cukup:
1. Buka halaman model di provider — biasanya ada info context window, max output tokens, supported parameters
2. Set parameter sesuai use case di Honcho (bukan sesuai hardware)
3. Perhatikan rate limits dan pricing per token kalau pakai free tier

Contoh info yang biasa ada di halaman model provider:
- Context window: 128K tokens
- Max output tokens: 4096
- Supported: `temperature`, `top_p`, `tool_choice`
- Rate limit: 40 req/min (free tier)

> **Intinya:** local = experiment hardware dulu baru tune parameter. Cloud = baca docs provider lalu sesuaikan dengan kebutuhan use case Honcho.

---

## Deriver — Pembentuk Memori Honcho

### Apa itu Deriver?

Deriver adalah **background worker** — proses yang jalan diam-diam di belakang layar tanpa perlu dipanggil manual. Tugasnya satu dan spesifik: **membentuk memori**.

Deriver bukan yang menjawab user — itu tugas Dialectic. Deriver bekerja paralel, mengamati percakapan yang terjadi, mengekstrak fakta penting, dan menyimpannya ke vector store sebagai observasi.

Analoginya seperti asisten yang duduk di sudut ruangan, mencatat semua hal penting dari percakapan tanpa ikut bicara — supaya nanti kalau ada yang butuh informasi tentang user, catatannya sudah siap.

```
User ngobrol dengan agent
         ↓
┌────────────────────────────┐     ┌────────────────────────────┐
│  Dialectic                 │     │  Deriver                   │
│  Menjawab user             │     │  Membentuk memori          │
│  Real-time, langsung       │     │  Async, di background      │
└────────────────────────────┘     └────────────────────────────┘
                                            ↓
                                   Observasi tersimpan
                                   di vector store
```

Kualitas Deriver langsung menentukan kualitas Dialectic — kalau Deriver buruk mengekstrak observasi, Dialectic tidak punya bahan yang bagus untuk menjawab. **Garbage in, garbage out.**

---

### Alur Kerja Lengkap Deriver

```
1. User kirim pesan via API
         ↓
2. Pesan masuk ke queue (antrian di DB)
         ↓
3. Deriver polling queue setiap POLLING_SLEEP_INTERVAL detik
         ↓
4. Tunggu akumulasi token mencapai REPRESENTATION_BATCH_MAX_TOKENS
         ↓
5. Claim work unit (lock session agar tidak diproses worker lain)
         ↓
6. Kirim batch pesan ke LLM: "ekstrak fakta dari percakapan ini"
         ↓
7. LLM return observasi:
   - Explicit: fakta langsung dari teks
   - Deductive: inferensi/kesimpulan dari konteks
         ↓
8. Observasi di-embed → disimpan ke vector store
         ↓
9. Lepas lock, ambil work unit berikutnya
```

**Session-based processing:** Pesan dari session yang sama selalu diproses secara kronologis — tidak pernah acak. Satu session/peer pair hanya diproses satu worker pada satu waktu, dijamin oleh mekanisme lock di DB.

---

### Penjelasan Settingan `DERIVER_*`

#### `DERIVER_ENABLED=true`
Master toggle. Set `false` untuk matikan background processing sepenuhnya — misalnya kalau kamu hanya butuh Honcho sebagai session storage tanpa fitur memori.

---

#### `DERIVER_WORKERS=1`
Jumlah session yang bisa diproses **bersamaan**. Setiap worker mengambil satu session/peer pair dan memproses semua antrian pesannya sampai habis sebelum ambil yang lain.

**Kapan perlu dinaikkan:** traffic tinggi, banyak user aktif bersamaan, antrian menumpuk.

**Perhatian:** naikkan sesuai kapasitas — lebih banyak worker = lebih banyak concurrent LLM calls = lebih banyak biaya API.

```
DERIVER_WORKERS=1   → proses 1 session sekaligus (default, cukup untuk dev/low traffic)
DERIVER_WORKERS=5   → proses 5 session paralel (medium traffic)
DERIVER_WORKERS=10  → proses 10 session paralel (high traffic)
```

**Contoh case:**

> 10 user aktif chat bersamaan dengan `WORKERS=1` → session diproses satu per satu → user ke-10 harus tunggu 9 session selesai dulu → observasi terlambat tersimpan.
>
> Dengan `WORKERS=5` → 5 session diproses paralel → antrian lebih cepat habis.

---

#### `DERIVER_POLLING_SLEEP_INTERVAL_SECONDS=1.0`
Jeda waktu (detik) antara setiap polling iteration ketika queue kosong atau semua worker sedang sibuk.

```
DERIVER_POLLING_SLEEP_INTERVAL_SECONDS=0.5  → lebih responsif, lebih banyak DB query
DERIVER_POLLING_SLEEP_INTERVAL_SECONDS=1.0  → default, balance antara responsif dan hemat
DERIVER_POLLING_SLEEP_INTERVAL_SECONDS=5.0  → hemat resource, cocok untuk low traffic
```

**Contoh case:**

> Aplikasi chatbot real-time — user expect memori langsung tersimpan. Set ke `0.5` agar Deriver lebih cepat mendeteksi pesan baru di queue.
>
> Aplikasi batch processing yang tidak butuh real-time — set ke `5.0` untuk hemat DB query.

---

#### `DERIVER_STALE_SESSION_TIMEOUT_MINUTES=5`
Mekanisme **crash recovery**. Ketika worker mengambil sebuah session, dia pasang "lock" di DB. Kalau worker crash tanpa sempat lepas lock, session itu akan stuck — tidak ada worker lain yang bisa ambil.

Setelah menit ini berlalu, lock dianggap stale dan otomatis dihapus. Session bisa diambil worker lain dan dilanjutkan dari titik terakhir yang berhasil diproses.

**Contoh case:**

> Worker sedang proses session user A. Tiba-tiba server restart. Lock session A tidak sempat dilepas.
>
> Dengan `STALE_SESSION_TIMEOUT_MINUTES=5`, setelah 5 menit lock otomatis hilang → worker baru ambil session A → lanjut proses dari pesan yang belum diproses → tidak ada data yang hilang.

---

#### `DERIVER_REPRESENTATION_BATCH_MAX_TOKENS=1024`
Deriver tidak langsung proses setiap pesan satu per satu. Dia **menunggu** sampai akumulasi token dari pesan-pesan yang belum diproses mencapai nilai ini, baru kirim semuanya ke LLM sekaligus.

Tujuannya: LLM mendapat **konteks yang cukup** untuk mengekstrak observasi yang bermakna. Satu pesan pendek saja tidak cukup konteks.

```
DERIVER_REPRESENTATION_BATCH_MAX_TOKENS=512   → batch kecil, proses lebih sering, konteks sedikit
DERIVER_REPRESENTATION_BATCH_MAX_TOKENS=1024  → default, balance
DERIVER_REPRESENTATION_BATCH_MAX_TOKENS=4096  → batch besar, konteks kaya, latency lebih tinggi
```

**Contoh case:**

> User kirim 5 pesan pendek berturut-turut:
> - "Halo" (5 token)
> - "Saya mau tanya soal Python" (8 token)
> - "Saya developer, kerja di startup" (7 token)
> - "Biasanya saya pakai FastAPI" (6 token)
> - "Lagi belajar async programming" (6 token)
>
> Total ~32 token. Dengan threshold 1024, Deriver masih tunggu pesan berikutnya sampai akumulasi cukup.
>
> Kalau langsung proses "Halo" saja → LLM tidak bisa ekstrak apapun yang bermakna.
> Kalau tunggu sampai ada konteks cukup → LLM bisa ekstrak: "user adalah developer yang pakai FastAPI dan sedang belajar async".

---

#### `DERIVER_FLUSH_ENABLED=false`
Kalau `true`, **bypass** threshold `REPRESENTATION_BATCH_MAX_TOKENS` — proses langsung tanpa tunggu batch penuh.

**Kapan pakai `true`:** development dan testing — kamu kirim 1 pesan test dan ingin langsung lihat hasilnya tanpa tunggu.

**Kenapa default `false`:** di production, proses terlalu dini = LLM dapat konteks terlalu sedikit = observasi kurang akurat.

**Contoh case:**

> Lagi develop fitur baru. Kirim pesan test: "Nama saya Budi".
>
> Dengan `FLUSH_ENABLED=false` → Deriver tunggu token threshold → bisa makan waktu lama kalau traffic rendah → kamu tidak tahu apakah observasi sudah tersimpan.
>
> Dengan `FLUSH_ENABLED=true` → langsung proses → observasi "nama user adalah Budi" tersimpan dalam hitungan detik → bisa langsung test Dialectic.

---

#### `DERIVER_MAX_INPUT_TOKENS=23000`
Hard cap token yang dikirim ke LLM dalam satu call. Percakapan yang melebihi ini akan dipotong dari awal — hanya bagian akhir yang dikirim.

Nilai ini tidak bisa dinaikkan melebihi 23000 — sudah di-hardcode sebagai batas maksimal di kode.

**Contoh case:**

> Session dengan percakapan sangat panjang — ribuan pesan selama berbulan-bulan. Kalau semua dikirim ke LLM sekaligus, bisa melebihi context window model.
>
> `MAX_INPUT_TOKENS=23000` memastikan hanya ~23K token terakhir yang dikirim — cukup untuk ekstrak observasi dari percakapan terbaru tanpa overflow.

---

#### `DERIVER_WORKING_REPRESENTATION_MAX_OBSERVATIONS=100`
Berapa banyak observasi yang bisa di-query sekaligus oleh Dialectic dan Dreamer saat mereka butuh "baca memori".

Makin besar = memori lebih kaya yang tersedia = jawaban Dialectic lebih informatif, tapi lebih berat di token dan latency.

**Contoh case:**

> User sudah pakai aplikasi 1 tahun. Ada 5000 observasi tersimpan tentang dia.
>
> Dengan `MAX_OBSERVATIONS=100`, Dialectic hanya ambil 100 observasi paling relevan (via semantic search) — tidak semua 5000. Ini yang membuat Honcho scalable untuk long-term use.
>
> Kalau dinaikkan ke `500`, Dialectic dapat konteks lebih kaya tapi token yang dikonsumsi per query jauh lebih besar.

---

#### `DERIVER_DEDUPLICATE=true`
Sebelum menyimpan observasi baru, cek apakah observasi serupa sudah ada. Kalau sudah ada, tidak disimpan ulang.

Mencegah vector store membengkak dengan data redundan yang memenuhi slot observasi tanpa menambah nilai.

**Contoh case:**

> Bulan Januari user bilang: "saya suka kopi"
> Bulan Maret user bilang lagi: "saya memang penggemar kopi"
>
> Tanpa deduplikasi → dua observasi serupa tersimpan → keduanya muncul saat search → memenuhi slot konteks Dialectic dengan informasi yang sama.
>
> Dengan `DEDUPLICATE=true` → observasi kedua dikenali sebagai duplikat → tidak disimpan → slot konteks lebih efisien.

---

#### `DERIVER_LOG_OBSERVATIONS=false`
Kalau `true`, isi pesan dan observasi yang diekstrak di-log ke metrics file. Sangat verbose.

**Hanya aktifkan untuk debug** — misalnya ingin lihat apakah LLM mengekstrak observasi yang benar dari percakapan tertentu. Matikan di production karena bisa log data sensitif user.

---

#### `DERIVER_QUEUE_ERROR_RETENTION_SECONDS=2592000`
Berapa lama queue item yang gagal diproses disimpan sebelum dihapus otomatis. Default 30 hari.

Berguna untuk audit — bisa lihat pesan mana yang gagal diproses dan kenapa.

---

### Bahaya "Junk" di Deriver

Ini salah satu tantangan nyata di production yang sering diabaikan.

Semakin banyak percakapan tidak bermakna yang masuk — spam, noise, chat kosong — semakin banyak potensi observasi sampah yang tersimpan. Dampaknya berlapis:

| Jangka | Dampak |
|---|---|
| Pendek | Vector store membengkak, slot konteks Dialectic terisi observasi tidak berguna |
| Menengah | Jawaban Dialectic makin tidak relevan karena konteks yang diterima LLM berkualitas rendah |
| Panjang | Dream harus kerja lebih keras konsolidasi junk, performa search makin berat |

**Contoh case:**

> Aplikasi customer service. Ada user iseng yang kirim ratusan pesan spam: "test", "haha", "123", "aaa".
>
> Tanpa filter → Deriver proses semua → LLM ekstrak observasi tidak berguna → vector store penuh sampah → user lain yang legitimate juga kena dampak karena resource terpakai untuk junk.

**Mitigasi bawaan Honcho:**
- `DEDUPLICATE=true` — junk yang sama tidak disimpan berulang
- **LLM Deriver yang bagus** — model yang selektif tidak akan mengekstrak observasi dari chat kosong seperti "haha" atau "ok"
- **Dream agent** — secara berkala konsolidasi dan hapus observasi redundan/tidak berguna

**Mitigasi dari sisi aplikasi (di luar Honcho):**
- Filter pesan sebelum dikirim ke Honcho — jangan kirim semua chat mentah
- Set `MAX_MESSAGE_SIZE` untuk batasi panjang pesan
- Validasi konten di layer aplikasi sebelum masuk ke Honcho session

---

## Peer Card — Kartu Profil Ringkas User

### Apa itu Peer Card?

Peer Card adalah **kartu profil ringkas** tentang seorang user/peer — berisi fakta-fakta stabil dan penting yang sudah terbukti dari waktu ke waktu. Bukan semua observasi, tapi yang sudah dikurasi dan dianggap cukup "permanen" untuk selalu tersedia.

Kalau observasi adalah "arsip lengkap", Peer Card adalah "ringkasan eksekutif" — langsung disuntik ke prompt Dialectic tanpa perlu search vector store sama sekali.

Contoh isi Peer Card:
```
- Nama: Budi
- Bekerja sebagai software developer di startup Jakarta
- Suka Python dan FastAPI
- Tidak suka meeting panjang
- INSTRUCTION: Selalu jawab dalam Bahasa Indonesia
- PREFERENCE: Suka jawaban singkat dan to the point
- TRAIT: Detail-oriented, suka dokumentasi yang rapi
```

Maksimal **40 entri** per Peer Card — dikurasi ketat, bukan dump semua fakta.

---

### Peer Card vs Observasi Biasa

| Aspek | Peer Card | Observasi |
|---|---|---|
| Isi | Fakta stabil, instruksi, trait permanen | Fakta spesifik dari percakapan |
| Storage | JSONB di tabel Peer | Vector store (pgvector) |
| Bisa dicari? | Tidak — tidak di-embed | Ya — via semantic search |
| Cara dibaca | Langsung inject ke prompt | Dicari via `search_memory` |
| Dibuat oleh | Dreamer saja | Deriver (explicit), Dreamer (deductive) |
| Batas | 40 entri | Tidak ada hard cap |
| Kecepatan akses | Instan, tanpa tool call | Butuh semantic search |

---

### Siapa yang Menulis Peer Card?

**Hanya Dreamer** — bukan Deriver, bukan Dialectic.

Deriver memang mengekstrak observasi dari percakapan, tapi dia tidak langsung menulis Peer Card. Dreamer yang bertugas mengkurasi — setelah mengamati ratusan observasi yang terkumpul, Dreamer memutuskan fakta mana yang sudah cukup terbukti dan stabil untuk masuk ke Peer Card.

Dua specialist Dreamer yang menulis Peer Card:
- **Deduction Specialist** — menulis fakta biografis stabil: nama, lokasi, pekerjaan, instruksi standing
- **Induction Specialist** — menulis trait dan preferensi yang sudah terbukti dari banyak observasi

---

### Alur Lengkap Peer Card

```
Percakapan user masuk
       ↓
Deriver ekstrak → simpan ratusan/ribuan observasi di vector store
       ↓
(setelah threshold observasi tercapai + idle timeout)
       ↓
Dreamer jalan — baca semua observasi
       ↓
Dreamer kurasi → fakta yang sudah terbukti stabil
       ↓
update_peer_card() → simpan ke Peer Card (max 40 entri, full replace)
       ↓
Dialectic dipanggil → baca Peer Card → inject langsung ke system prompt
       ↓
LLM jawab dengan konteks identitas user yang selalu fresh
```

Update Peer Card bersifat **full replace** — bukan append. Setiap kali Dreamer update, dia kirim seluruh list yang sudah dideduplikasi. Ini menjaga Peer Card tetap bersih dan tidak redundan.

---

### Contoh Case Nyata

**Case 1: Instruksi permanen via Peer Card**

> User di awal setup bilang: "Tolong selalu jawab saya dalam Bahasa Indonesia, saya tidak nyaman dengan Bahasa Inggris"
>
> Deriver simpan sebagai observasi biasa. Setelah beberapa waktu, Dreamer jalan → kenali ini sebagai instruksi standing yang permanen → masuk ke Peer Card sebagai:
> `INSTRUCTION: Selalu jawab dalam Bahasa Indonesia`
>
> Sekarang setiap kali Dialectic dipanggil, instruksi ini langsung ada di system prompt — tanpa perlu search vector store. Tidak ada risiko instruksi penting ini "tidak ketemu" saat search.

---

**Case 2: Peer Card sebagai fast path identitas**

> Dialectic dipanggil: "Siapa user ini?"
>
> Tanpa Peer Card → Dialectic harus panggil `search_memory`, `get_peer_card`, tunggu hasil → baru bisa jawab → latency lebih tinggi.
>
> Dengan Peer Card → profil user sudah ada di system prompt sejak awal → Dialectic langsung tahu siapa user ini bahkan sebelum mulai berpikir → lebih cepat, lebih efisien.

---

**Case 3: Peer Card terlalu penuh**

> User sudah pakai aplikasi 2 tahun. Dreamer terus update Peer Card. Tapi batas 40 entri membuat Dreamer harus selektif — fakta lama yang sudah tidak relevan digantikan fakta baru yang lebih penting.
>
> Contoh: dulu tersimpan "bekerja di startup X" → user pindah kerja → Dreamer update → entri lama diganti "bekerja di perusahaan Y" → Peer Card selalu mencerminkan kondisi terkini.

---

### Setting `PEER_CARD_ENABLED`

Hanya ada satu env var untuk Peer Card:

```env
PEER_CARD_ENABLED=true  # default
```

Kalau di-set `false`:
- Dreamer tidak akan menulis/update Peer Card
- Dialectic tidak akan inject Peer Card ke prompt
- Semua konteks identitas user harus dicari via semantic search seperti observasi biasa

**Kapan matikan Peer Card:**
- Eksperimen/testing — ingin lihat performa Dialectic murni tanpa Peer Card
- Use case yang tidak butuh profil user permanen (misal: aplikasi one-shot tanpa long-term memory)

**Untuk production dengan long-term users: biarkan `true`.** Peer Card adalah salah satu fitur yang membuat Honcho terasa "mengenal" user secara konsisten dari waktu ke waktu.

---

## Dialectic — Otak yang Menjawab

### Apa itu Dialectic?

Dialectic adalah komponen yang dipanggil ketika agent atau aplikasi butuh informasi tentang user. Dia yang menerima query, menggali memori yang relevan dari vector store, dan menghasilkan jawaban yang diperkaya konteks.

Kalau Deriver adalah yang **menyimpan** memori, Dialectic adalah yang **menggunakan** memori itu untuk menjawab.

```
Aplikasi/Agent tanya:
"Apa yang kamu tahu tentang preferensi kerja user ini?"
         ↓
Dialectic gali memori → temukan observasi relevan
         ↓
Jawab dengan konteks yang tepat:
"User adalah developer yang suka Python, tidak suka meeting panjang,
 biasanya produktif di pagi hari"
```

---

### Alur Lengkap Dialectic Menjawab Query

```
Query masuk ke POST /peers/{peer_id}/chat
         ↓
Validasi peer, session, workspace
         ↓
Baca Peer Card → inject ke system prompt (jika PEER_CARD_ENABLED)
         ↓
Inject session history otomatis ke prompt (DIALECTIC_SESSION_HISTORY_MAX_TOKENS)
         ↓
Prefetch observasi relevan via semantic search → append ke query
         ↓
LLM mulai berpikir — boleh panggil tools sampai MAX_TOOL_ITERATIONS kali:
  ┌─ search_memory              → cari observasi di vector store
  ├─ get_recent_history         → ambil history percakapan terbaru
  ├─ search_messages            → cari pesan spesifik
  ├─ get_observation_context    → ambil konteks sekitar observasi
  ├─ create_observations_deductive → buat observasi baru dari reasoning
  └─ dll
         ↓
Iterasi habis atau LLM puas → generate final answer
         ↓
Return response
```

---

### Reasoning Level — Konsep Paling Penting di Dialectic

Setiap query ke Dialectic bisa punya "kedalaman berpikir" yang berbeda via parameter `reasoning_level`. Ini yang mengontrol seberapa dalam Dialectic menggali memori sebelum menjawab.

| Level | Tool Iterations | Max Output | Tool Choice | Karakter |
|---|---|---|---|---|
| `minimal` | 1 | 250 token | Wajib pakai tool | Super cepat, jawaban pendek, konteks minimal |
| `low` | 5 | 8192 token | Wajib pakai tool | **Default** — balance kecepatan dan kualitas |
| `medium` | 2 | 8192 token | Bebas | Lebih cepat dari low, lebih dalam dari minimal |
| `high` | 4 | 8192 token | Bebas | Analisis lebih dalam |
| `max` | 10 | 8192 token | Bebas | Paling dalam, paling lambat, paling mahal |

**`TOOL_CHOICE`:**
- `"any"` / wajib → model dipaksa memanggil minimal satu tool sebelum jawab
- bebas → model bisa langsung jawab tanpa tool kalau merasa sudah cukup konteks

---

### Strategi Level per Model — Best Practice

Tidak semua query butuh model yang sama kuatnya. Membedakan model per level adalah cara paling efektif menghemat biaya tanpa mengorbankan kualitas.

```
Level minimal/low  → query sederhana, jawaban pendek
                   → pakai model kecil/murah
                   → 80-90% dari total request biasanya di sini

Level high/max     → query kompleks, butuh reasoning dalam
                   → pakai model besar/kuat
                   → hanya 10-20% request
```

**Contoh setup optimal:**

```env
# 80% request — cepat dan murah
DIALECTIC_LEVELS__minimal__MODEL_CONFIG__MODEL=meta/llama-3.1-8b-instruct
DIALECTIC_LEVELS__minimal__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__low__MODEL_CONFIG__MODEL=meta/llama-3.1-8b-instruct
DIALECTIC_LEVELS__low__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# 15% request — balance kualitas dan biaya
DIALECTIC_LEVELS__medium__MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DIALECTIC_LEVELS__medium__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__high__MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DIALECTIC_LEVELS__high__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# 5% request — kualitas maksimal
DIALECTIC_LEVELS__max__MODEL_CONFIG__MODEL=nvidia/llama-3.1-nemotron-ultra-253b-v1
DIALECTIC_LEVELS__max__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```

Dampak nyata strategi ini:
- **Hemat biaya** — mayoritas request pakai model murah, model mahal hanya dipanggil kalau perlu
- **Lebih cepat** — model kecil latency jauh lebih rendah, user experience lebih responsif
- **Kualitas tetap terjaga** — query kompleks tetap dapat model terbaik

> **Kuncinya ada di sisi aplikasi** — kamu yang menentukan kapan kirim request dengan level apa. Kalau semua request pakai `max`, biaya meledak. Kalau semua pakai `minimal`, kualitas jelek. Strategi level yang tepat adalah seni tersendiri.

---

### Semua Setting `DIALECTIC_*`

#### `DIALECTIC_MAX_OUTPUT_TOKENS=8192`
Global fallback batas token output untuk semua level. Berlaku untuk level yang tidak set `MAX_OUTPUT_TOKENS` sendiri. Hanya level `minimal` yang override ini (250 token).

**Contoh case:**

> Aplikasi yang butuh jawaban sangat panjang dan detail — naikkan ke `16384`.
> Aplikasi chat ringan yang tidak butuh jawaban panjang — turunkan ke `2048` untuk hemat token.

---

#### `DIALECTIC_MAX_INPUT_TOKENS=100000`
Guard total token yang masuk ke LLM — system prompt + Peer Card + session history + tool results + query. Kalau total melebihi ini, input dipotong.

Default `100000` sudah sangat besar — cukup untuk hampir semua use case. Turunkan kalau pakai model dengan context window kecil.

**Contoh case:**

> Pakai model lokal dengan context window 8K. Set `DIALECTIC_MAX_INPUT_TOKENS=7000` agar tidak overflow context window model.

---

#### `DIALECTIC_HISTORY_TOKEN_LIMIT=8192`
Batas token khusus saat agent memanggil tool `get_recent_history` di dalam tool loop. Berbeda dari `SESSION_HISTORY_MAX_TOKENS` — ini berlaku saat agent aktif mencari history via tool, bukan injeksi otomatis.

**Contoh case:**

> Dialectic level `max` sedang analisis mendalam. Di iterasi ke-3, agent panggil `get_recent_history` untuk lihat pola percakapan terbaru. Session sudah punya 500 pesan — kalau semua dikembalikan, context window meledak.
>
> `HISTORY_TOKEN_LIMIT=8192` memastikan tool hanya kembalikan history terbaru sampai 8192 token — cukup untuk lihat pola terkini tanpa overflow.

---

#### `DIALECTIC_SESSION_HISTORY_MAX_TOKENS=4096`
Token limit untuk injeksi **otomatis** session history ke system prompt sebelum agent mulai berpikir. Bukan via tool — langsung di-inject.

Set `0` untuk disable injeksi otomatis ini.

**Contoh case:**

> User sedang dalam percakapan aktif:
> - Pesan 1: "Saya mau buat API dengan FastAPI"
> - Pesan 2: "Pakai PostgreSQL untuk database-nya"
> - Pesan 3: "Tolong rekomendasikan struktur folder yang bagus"
>
> Tanpa `SESSION_HISTORY_MAX_TOKENS` → Dialectic tidak tahu konteks percakapan terkini → jawaban tidak nyambung dengan diskusi yang sedang berlangsung.
>
> Dengan `SESSION_HISTORY_MAX_TOKENS=4096` → pesan-pesan terbaru otomatis ada di prompt → Dialectic tahu konteks: "user sedang buat FastAPI + PostgreSQL" → jawaban relevan dengan diskusi aktif.

---

### Contoh Case Lengkap per Level

**Case 1: `minimal` — autocomplete dan suggestion cepat**

> Fitur: saat user mulai ketik di search bar, tampilkan suggestion berdasarkan preferensi.
>
> Butuh: jawaban dalam <200ms, cukup 1-2 kata atau kalimat pendek.
>
> Setup:
> ```env
> DIALECTIC_LEVELS__minimal__MODEL_CONFIG__MODEL=meta/llama-3.1-8b-instruct
> DIALECTIC_LEVELS__minimal__MAX_OUTPUT_TOKENS=50
> ```
>
> Query: "Tag apa yang relevan untuk user ini?" → jawab: "Python, FastAPI, backend"

---

**Case 2: `low` — default untuk sebagian besar use case**

> Fitur: agent menjawab pertanyaan user dengan konteks personal.
>
> Query: "Apa framework yang biasa dipakai user ini?"
>
> Dialectic panggil `search_memory` 1-2 kali → temukan observasi relevan → jawab dengan konteks yang cukup. Cepat, akurat, tidak berlebihan.

---

**Case 3: `max` — analisis mendalam**

> Fitur: dashboard admin ingin laporan lengkap tentang user.
>
> Query: "Buat ringkasan komprehensif tentang user ini — kepribadian, kebiasaan kerja, preferensi, dan pola interaksi selama 6 bulan terakhir"
>
> Dialectic boleh panggil tools 10 kali:
> - `search_memory` beberapa kali dengan query berbeda
> - `get_recent_history` untuk lihat pola terbaru
> - `get_observation_context` untuk detail spesifik
> - `create_observations_deductive` untuk buat inferensi baru
>
> Hasilnya: laporan komprehensif yang menggali semua sudut memori user.

---

**Case 4: Model berbeda per level menghemat biaya**

> Aplikasi dengan 1000 request/hari:
> - 800 request level `minimal`/`low` → pakai model 8B → murah, cepat
> - 150 request level `medium`/`high` → pakai model 70B → balance
> - 50 request level `max` → pakai model 253B → mahal tapi jarang
>
> Vs semua pakai model 70B:
> - Biaya bisa 3-5x lebih mahal untuk hasil yang sama
> - Latency level minimal/low jadi lambat tidak perlu

---

## Webhook Settings — Notifikasi Event ke Aplikasi

### Apa itu Webhook di Honcho?

Webhook adalah mekanisme **notifikasi otomatis** — Honcho mengirim HTTP POST ke URL yang kamu daftarkan setiap kali event tertentu terjadi. Berguna untuk aplikasi yang perlu tahu kapan Honcho selesai memproses sesuatu tanpa harus polling terus-menerus.

> **Penting:** Webhook delivery berjalan melalui deriver queue — artinya `DERIVER_ENABLED=true` wajib untuk webhook bisa terkirim.

---

### Event yang Tersedia

| Event | Trigger | Payload |
|---|---|---|
| `queue.empty` | Setelah semua pesan dalam satu session selesai diproses deriver | `workspace_id`, `queue_type`, `session_id`, `observer`, `observed` |
| `test.event` | Manual trigger untuk test endpoint | `workspace_id` |

**Contoh case `queue.empty`:**

> Aplikasi kirim 10 pesan sekaligus ke Honcho session. Aplikasi perlu tahu kapan semua pesan selesai diproses dan observasi sudah tersimpan — baru boleh panggil Dialectic untuk query memori terbaru.
>
> Tanpa webhook → aplikasi harus polling Honcho terus-menerus: "sudah selesai belum? sudah belum?" → boros resource.
>
> Dengan webhook `queue.empty` → Honcho kirim notifikasi ke URL aplikasi saat queue kosong → aplikasi langsung tahu, tidak perlu polling.

---

### Bagaimana Delivery Bekerja

```
Event terjadi (misal: queue kosong)
         ↓
Honcho tulis webhook task ke DB queue
         ↓
Deriver ambil task dari queue
         ↓
Generate HMAC-SHA256 signature dari payload menggunakan WEBHOOK_SECRET
         ↓
HTTP POST ke semua URL endpoint yang terdaftar (concurrent)
Header: X-Honcho-Signature: {signature}
Timeout: 30 detik per request
```

> **Tidak ada retry** — jika delivery gagal (timeout, non-2xx, error), hanya di-log. Tidak ada re-enqueue otomatis. Pastikan endpoint kamu reliable dan cepat merespons.

---

### Verifikasi Signature di Sisi Aplikasi

Setiap webhook request punya header `X-Honcho-Signature`. Verifikasi ini untuk memastikan request benar-benar dari Honcho, bukan dari pihak lain.

```python
import hmac
import hashlib

def verify_webhook(payload_body: bytes, signature: str, secret: str) -> bool:
    expected = hmac.new(
        secret.encode(),
        payload_body,
        hashlib.sha256
    ).hexdigest()
    return hmac.compare_digest(expected, signature)
```

---

### Setting `WEBHOOK_*`

```env
# HMAC-SHA256 signing key — wajib diset jika ada webhook endpoint terdaftar
WEBHOOK_SECRET=your-secret-key-here

# Batas maksimum webhook endpoint per workspace (default: 10)
WEBHOOK_MAX_WORKSPACE_LIMIT=10
```

**`WEBHOOK_SECRET`** — kunci untuk sign setiap payload. Sama antara Honcho dan aplikasi penerima. Kalau tidak diset tapi ada endpoint terdaftar, signature tidak bisa diverifikasi.

**`WEBHOOK_MAX_WORKSPACE_LIMIT`** — satu workspace bisa daftarkan maksimal 10 URL endpoint. Naikkan kalau butuh kirim notifikasi ke banyak sistem sekaligus.

---

## Monitoring and Observability — Sentry

### Apa itu Sentry di Honcho?

Sentry adalah layanan **error tracking** — setiap exception yang tidak tertangani di Honcho otomatis dikirim ke dashboard Sentry kamu. Berguna untuk production monitoring: tahu ada error sebelum user lapor.

### Apa yang Di-track Sentry

- Semua unhandled exception di FastAPI routes
- Error di deriver queue manager, enqueue, dreamer, dream scheduler
- LLM call failures (via `ai_track`)
- Cache connection failures
- Telemetry emit failures

> **Tidak di-track:** `HonchoException` dan `ValidationError` — ini error yang sudah dihandle Honcho sendiri (misal: resource not found, input tidak valid). Tidak perlu masuk Sentry.

### Contoh Case

> Production app tiba-tiba Deriver berhenti memproses queue. Tidak ada user yang lapor karena aplikasi masih bisa chat — tapi memori tidak tersimpan.
>
> Tanpa Sentry → kamu tidak tahu ada masalah sampai user komplain "kenapa bot tidak ingat saya?"
>
> Dengan Sentry → exception di deriver langsung muncul di dashboard → kamu tahu dalam hitungan menit → bisa fix sebelum berdampak luas.

### Setting `SENTRY_*`

```env
SENTRY_ENABLED=false               # Master toggle, default false
SENTRY_DSN=your-sentry-dsn-here   # Wajib jika ENABLED=true, dapat dari dashboard Sentry
SENTRY_RELEASE=1.0.0               # Versi release untuk tracking regresi
SENTRY_ENVIRONMENT=production      # Tag environment: production, staging, development
SENTRY_TRACES_SAMPLE_RATE=0.1     # 10% transaksi di-trace (0.0–1.0)
SENTRY_PROFILES_SAMPLE_RATE=0.1   # 10% profiling (0.0–1.0)
```

**`SENTRY_TRACES_SAMPLE_RATE`** — jangan set `1.0` di production traffic tinggi, bisa mahal. `0.1` (10%) sudah cukup untuk dapat gambaran performa.

**`SENTRY_ENVIRONMENT`** — penting untuk filter di dashboard Sentry. Pisahkan `production` dan `staging` agar alert tidak campur aduk.

---

## Prometheus Metrics — Pull-based Monitoring

### Apa itu Prometheus di Honcho?

Honcho mengekspos endpoint `/metrics` dalam format Prometheus. Prometheus server kamu bisa scrape endpoint ini secara berkala untuk monitoring performa dan usage.

### Metric yang Di-expose

| Metric | Label | Dicatat saat |
|---|---|---|
| `api_requests` | `method`, `endpoint`, `status_code` | Setiap HTTP request selesai |
| `messages_created` | `workspace_name` | Batch message creation |
| `dialectic_calls` | `workspace_name`, `reasoning_level` | Setiap `/peers/{id}/chat` call |
| `deriver_queue_items_processed` | `workspace_name`, `task_type` | Setiap queue item selesai diproses |
| `deriver_tokens_processed` | `task_type`, `token_type`, `component` | Token usage di deriver/summarizer |
| `dialectic_tokens_processed` | `token_type`, `component`, `reasoning_level` | Token usage di dialectic |
| `dreamer_tokens_processed` | `specialist_name`, `token_type` | Token usage di dreamer |

### Contoh Case

> Kamu curiga biaya LLM membengkak. Dengan `dialectic_tokens_processed` berlabel `reasoning_level`, kamu bisa lihat di Grafana: ternyata 60% request pakai level `max` padahal seharusnya `low`. Ada bug di aplikasi yang salah set reasoning level.
>
> Tanpa metrics → debugging buta, tidak tahu dari mana biaya datang.
> Dengan metrics → langsung ketahuan dalam hitungan menit.

### Setting `METRICS_*`

```env
METRICS_ENABLED=false      # Toggle endpoint /metrics, default false
METRICS_NAMESPACE=honcho   # Label namespace pada semua counter, inherit dari NAMESPACE
```

**Kapan aktifkan:** production dengan Prometheus + Grafana stack. Untuk development tidak perlu.

---

## CloudEvents Telemetry — Analytics Events

### Apa itu CloudEvents Telemetry?

Berbeda dari Prometheus (pull-based), CloudEvents Telemetry adalah **push-based** — Honcho aktif mengirim event analytics ke endpoint yang kamu tentukan. Format mengikuti standar CloudEvents spec.

Berguna untuk: audit trail, analytics pipeline, debugging detail alur kerja Honcho.

### Event yang Dikirim

| Event | Trigger |
|---|---|
| `representation.completed` | Deriver selesai proses batch pesan |
| `dream.run` | Full dream orchestration selesai |
| `dream.specialist` | Tiap specialist (deduction/induction) selesai |
| `dialectic.completed` | `/peers/{id}/chat` selesai |
| `agent.iteration` | Tiap LLM call dalam agentic loop |
| `agent.tool.conclusions.created` | Tool `create_observations` dieksekusi |
| `agent.tool.conclusions.deleted` | Tool `delete_observations` dieksekusi |
| `agent.tool.peer_card.updated` | Tool `update_peer_card` dieksekusi |
| `agent.tool.summary.created` | Summary dibuat |
| `deletion.completed` | Async deletion task selesai |
| `reconciliation.sync_vectors.completed` | Vector sync cycle selesai |

### Bagaimana Batching Bekerja

```
emit() dipanggil (non-blocking)
         ↓
Event masuk buffer (max MAX_BUFFER_SIZE=10000)
         ↓
Background task flush setiap FLUSH_INTERVAL_SECONDS=1.0 detik
ATAU segera flush jika buffer mencapai FLUSH_THRESHOLD=50
         ↓
Kirim batch hingga BATCH_SIZE=100 event per HTTP POST
         ↓
Jika gagal → retry MAX_RETRIES=3 kali (exponential backoff: 1s, 2s, 4s)
         ↓
Jika buffer penuh (>MAX_BUFFER_SIZE) → event terlama di-drop
```

> **Event ID deterministik** — SHA-256 dari `event_type:resource_id:timestamp`. Memungkinkan deduplication di sisi penerima jika ada retry.

### Contoh Case

> Kamu ingin audit: "observasi apa yang dibuat Dreamer untuk user X pada tanggal Y?"
>
> Dengan telemetry `agent.tool.conclusions.created` → setiap kali tool `create_observations` dipanggil, event dikirim ke pipeline kamu lengkap dengan detail observasi yang dibuat → bisa di-query kapan saja untuk audit.

### Setting `TELEMETRY_*`

```env
TELEMETRY_ENABLED=false                          # Master toggle
TELEMETRY_ENDPOINT=https://your-endpoint/events  # URL tujuan event
TELEMETRY_HEADERS={"Authorization": "Bearer token"}  # Auth header (JSON string)
TELEMETRY_BATCH_SIZE=100                         # Max event per batch POST
TELEMETRY_FLUSH_INTERVAL_SECONDS=1.0             # Interval periodic flush
TELEMETRY_FLUSH_THRESHOLD=50                     # Trigger immediate flush
TELEMETRY_MAX_RETRIES=3                          # Max retry per batch gagal
TELEMETRY_MAX_BUFFER_SIZE=10000                  # Max event di buffer
TELEMETRY_NAMESPACE=honcho                       # Bagian dari source CloudEvent
```

**Tuning untuk high traffic:**
- Naikkan `BATCH_SIZE` dan `FLUSH_THRESHOLD` untuk kurangi frekuensi HTTP POST
- Naikkan `MAX_BUFFER_SIZE` kalau event sering di-drop saat traffic spike
- Turunkan `FLUSH_INTERVAL_SECONDS` kalau butuh near-realtime analytics

---

## Cache — Redis untuk Performa

### Apa itu Cache di Honcho?

Honcho meng-cache resource yang sering diakses (workspace, peer, session, collection) di Redis untuk mengurangi beban DB. Setiap request ke API biasanya butuh lookup beberapa resource — tanpa cache, setiap lookup = query DB.

### Apa yang Di-cache

| Resource | Cache key pattern | TTL |
|---|---|---|
| Workspace | `{namespace}:v2:workspace:{workspace_name}` | `DEFAULT_TTL_SECONDS` |
| Peer | `{namespace}:v2:workspace:{workspace_name}:peer:{peer_name}` | `DEFAULT_TTL_SECONDS` |
| Session | Pattern serupa | `DEFAULT_TTL_SECONDS` |
| Collection | Pattern serupa | `DEFAULT_TTL_SECONDS` |

Saat resource di-update atau di-delete, cache key langsung di-invalidate.

### Distributed Lock — Mencegah Cache Stampede

Tanpa lock, kalau 100 request datang bersamaan saat cache miss, semua 100 request akan query DB sekaligus — membebani DB. Honcho pakai distributed lock: hanya 1 request yang fetch DB, sisanya tunggu hasil dari cache.

```
100 request bersamaan, cache miss
         ↓
Request #1 dapat lock → fetch DB → simpan ke cache → lepas lock
Request #2-100 tunggu lock → dapat hasil dari cache
         ↓
DB hanya kena 1 query, bukan 100
```

### Contoh Case

> Aplikasi dengan 500 concurrent users, semua di workspace yang sama. Setiap request butuh lookup workspace.
>
> Tanpa cache → 500 query DB per detik hanya untuk lookup workspace → DB kewalahan.
>
> Dengan cache → workspace di-cache 5 menit → 500 request baca dari Redis → DB hampir tidak tersentuh untuk lookup ini.

### Fallback ke In-Memory

Kalau Redis tidak bisa dikoneksi, Honcho otomatis fallback ke in-memory cache. Tidak ada downtime, tapi:
- In-memory cache tidak shared antar instance — kalau deploy multi-instance, tiap instance punya cache sendiri
- Tidak ada persistence — restart = cache kosong

### Setting `CACHE_*`

```env
CACHE_ENABLED=false                                    # Toggle Redis cache
CACHE_URL=redis://localhost:6379/0?suppress=true       # Redis connection URL
CACHE_NAMESPACE=honcho                                 # Prefix semua cache key
CACHE_DEFAULT_TTL_SECONDS=300                          # TTL item di cache (5 menit)
CACHE_DEFAULT_LOCK_TTL_SECONDS=5                       # TTL distributed lock
```

**`CACHE_DEFAULT_TTL_SECONDS`** — makin besar = lebih hemat DB query, tapi data bisa stale lebih lama. 300 detik (5 menit) sudah balance untuk kebanyakan use case.

**`CACHE_DEFAULT_LOCK_TTL_SECONDS`** — jangan terlalu besar. Kalau lock holder crash, lock baru dilepas setelah TTL ini. 5 detik sudah cukup untuk hampir semua DB query.

**Kapan aktifkan:** production dengan traffic signifikan. Development tidak perlu.

---

## Vector Store Settings — Penyimpanan Vector

### Apa itu Vector Store di Honcho?

Vector store adalah tempat semua embedding (hasil konversi teks ke vector) disimpan. Ini yang memungkinkan semantic search — mencari observasi berdasarkan kemiripan makna, bukan keyword.

### Tiga Pilihan Vector Store

| Tipe | Keterangan | Kapan Pakai |
|---|---|---|
| `pgvector` | Vector disimpan di PostgreSQL (default) | Development, production skala kecil-menengah |
| `turbopuffer` | External cloud vector store | Production skala besar, butuh performa search tinggi |
| `lancedb` | Embedded local, data di disk | Self-hosted, tidak mau external dependency |

### Contoh Case per Tipe

**`pgvector` — paling simpel:**

> Startup baru, traffic masih kecil, sudah pakai PostgreSQL. Tidak perlu setup tambahan — vector langsung disimpan di DB yang sama. Satu infrastruktur, lebih mudah dikelola.

**`turbopuffer` — skala besar:**

> Aplikasi dengan jutaan observasi dari ratusan ribu user. pgvector mulai lambat untuk similarity search di skala ini. Migrasi ke Turbopuffer untuk performa search yang lebih baik dan scalable.

**`lancedb` — self-hosted:**

> Perusahaan dengan kebijakan data tidak boleh keluar dari infrastruktur sendiri. LanceDB embedded langsung di server, tidak ada external API call untuk vector operations.

---

### Dimensi Vector — Wajib Konsisten

`VECTOR_STORE_DIMENSIONS` harus selalu sama dengan `EMBEDDING_VECTOR_DIMENSIONS`. Honcho memvalidasi ini saat startup — jika berbeda, server tidak mau jalan.

Ini kembali ke prinsip yang sudah dibahas di section Embedding: **pilih dimensi dari awal dan konsisten**. Mengubah dimensi = reset semua vector.

| Model Embedding | Dimensi |
|---|---|
| `text-embedding-3-small` (OpenAI) | 1536 (default) |
| `text-embedding-3-large` (OpenAI) | 3072 |
| `nvidia/nv-embedqa-e5-v5` (NVIDIA NIM) | 1024 |
| `nomic-embed-text` (Ollama) | 768 |

---

### Migrasi dari pgvector ke External Store

`VECTOR_STORE_MIGRATED` adalah flag untuk migrasi bertahap tanpa downtime:

```
Fase 1: TYPE=turbopuffer, MIGRATED=false
  → Honcho masih baca/tulis ke pgvector
  → Reconciler mulai sync vector baru ke Turbopuffer di background
  → Tidak ada downtime

Fase 2: Setelah semua vector tersync
  → Set MIGRATED=true
  → Honcho sekarang baca/tulis ke Turbopuffer
  → pgvector tidak lagi dipakai untuk vector operations
```

Selama `MIGRATED=false`, sistem masih pakai pgvector meskipun `TYPE` sudah diset ke external store. Ini safety net — tidak ada data yang hilang selama migrasi.

### Reconciliation — Background Sync

Reconciler berjalan di dalam deriver, sync vector ke external store setiap `RECONCILIATION_INTERVAL_SECONDS` (default 5 menit):

```
Setiap 5 menit:
  → Ambil dokumen dengan sync_state="pending" (batch 50)
  → Upsert ke external vector store
  → Update sync_state="synced"
  → Dokumen yang di-delete → hapus dari external store → hard delete dari DB
  → Jika gagal 5x → mark "failed" → butuh intervensi manual
```

### Setting `VECTOR_STORE_*`

```env
# Tipe vector store
VECTOR_STORE_TYPE=pgvector          # pgvector | turbopuffer | lancedb

# Flag migrasi — false selama masih pakai pgvector atau migrasi belum selesai
VECTOR_STORE_MIGRATED=false

# Dimensi vector — HARUS sama dengan EMBEDDING_VECTOR_DIMENSIONS
# VECTOR_STORE_DIMENSIONS=1536

# Turbopuffer (wajib jika TYPE=turbopuffer)
# VECTOR_STORE_TURBOPUFFER_API_KEY=your-api-key
# VECTOR_STORE_TURBOPUFFER_REGION=gcp-us-east4

# LanceDB (wajib jika TYPE=lancedb)
# VECTOR_STORE_LANCEDB_PATH=./lancedb_data

# Interval reconciliation background sync (default: 5 menit)
# VECTOR_STORE_RECONCILIATION_INTERVAL_SECONDS=300
```

---

## Summary — Peringkas Session History

### Apa itu Summary?

Summary adalah komponen yang secara berkala **merangkum history percakapan** dalam sebuah session. Tujuannya menjaga context window tetap efisien — daripada kirim ribuan pesan mentah ke LLM, kirim ringkasannya saja.

Tanpa summary, session yang sudah berjalan lama akan punya history yang sangat panjang. Setiap kali Dialectic butuh konteks percakapan, dia harus baca semua pesan dari awal — boros token, lambat, dan bisa overflow context window model.

```
Session berjalan lama → ratusan pesan terakumulasi
         ↓
Summary agent jalan secara berkala
         ↓
Buat ringkasan: "short summary" setiap 20 pesan
               "long summary" setiap 60 pesan
         ↓
Dialectic pakai ringkasan ini sebagai konteks history
         ↓
Hemat token, tetap dapat konteks yang relevan
```

---

### Dua Jenis Summary

| Jenis | Trigger | Max Token Output | Fungsi |
|---|---|---|---|
| Short summary | Setiap 20 pesan | 1000 token | Ringkasan percakapan terbaru |
| Long summary | Setiap 60 pesan | 4000 token | Ringkasan komprehensif jangka panjang |

---

### Contoh Case

**Case 1: Session customer service panjang**

> User chat dengan support bot selama 2 jam, total 80 pesan. Tanpa summary, setiap kali Dialectic dipanggil harus baca 80 pesan — boros token.
>
> Dengan summary:
> - Pesan ke-20 → short summary dibuat: "User melaporkan masalah login, sudah coba reset password tapi gagal"
> - Pesan ke-40 → short summary baru: "Masalah login ternyata karena 2FA, user belum setup authenticator app"
> - Pesan ke-60 → long summary dibuat: "User berhasil setup 2FA setelah panduan step-by-step, masalah login terselesaikan"
>
> Dialectic cukup baca long summary + beberapa pesan terbaru — tidak perlu baca 80 pesan.

**Case 2: Model ringan untuk Summary**

> Summary hanya butuh merangkum teks — tidak perlu tool calling, tidak perlu reasoning kompleks. Model 8B sudah lebih dari cukup.
>
> Pakai model besar untuk Summary = buang-buang biaya. Alokasikan model besar untuk Deriver dan Dialectic yang lebih butuh.

---

### Rekomendasi Model untuk Summary

Summary tidak butuh tool calling dan tidak butuh reasoning mendalam — cukup model yang bagus dalam merangkum teks.

| Model | Provider | Catatan |
|---|---|---|
| `meta/llama-3.1-8b-instruct` | NVIDIA NIM / Ollama | Cukup untuk summary, hemat biaya |
| `meta/llama-3.2-3b-instruct` | NVIDIA NIM | Lebih ringan lagi, cocok untuk summary pendek |
| `mistralai/mistral-7b-instruct` | NVIDIA NIM / Ollama | Alternatif bagus untuk summarization |
| `qwen/qwen2.5-7b-instruct` | NVIDIA NIM | Bagus untuk teks panjang |

---

### Setting `SUMMARY_*`

```env
# Master toggle (default: true)
# SUMMARY_ENABLED=true

# Model untuk summary — cukup model ringan
SUMMARY_MODEL_CONFIG__TRANSPORT=openai
SUMMARY_MODEL_CONFIG__MODEL=meta/llama-3.1-8b-instruct
SUMMARY_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Trigger threshold
# SUMMARY_MESSAGES_PER_SHORT_SUMMARY=20   # Short summary setiap N pesan
# SUMMARY_MESSAGES_PER_LONG_SUMMARY=60    # Long summary setiap N pesan

# Batas output token per jenis summary
# SUMMARY_MAX_TOKENS_SHORT=1000
# SUMMARY_MAX_TOKENS_LONG=4000

# Thinking (opsional, untuk model yang support)
# SUMMARY_MODEL_CONFIG__THINKING_EFFORT=minimal
```

**Kapan ubah threshold:**
- Traffic tinggi dengan session panjang → turunkan `MESSAGES_PER_SHORT_SUMMARY` agar summary lebih sering dibuat
- Session biasanya pendek → naikkan threshold agar tidak boros LLM call untuk session yang tidak perlu dirangkum

---

## Dream — Konsolidasi Memori

### Apa itu Dream?

Dream adalah komponen yang bekerja seperti **"tidur dan memproses memori"** — mirip bagaimana otak manusia mengkonsolidasi ingatan saat tidur. Dream berjalan di background, membaca semua observasi yang sudah terkumpul, lalu:

- Menghapus observasi yang redundan/duplikat
- Menggabungkan observasi yang saling berkaitan
- Mengupdate Peer Card dengan fakta yang sudah terbukti stabil
- Membuat inferensi baru dari pola yang ditemukan

Tanpa Dream, vector store akan terus membengkak dengan observasi yang semakin redundan seiring waktu. Dream adalah "tukang bersih-bersih" memori Honcho.

```
Deriver terus tambah observasi baru
         ↓
Setelah threshold tercapai + idle timeout
         ↓
Dream jalan di background
         ↓
┌─────────────────────────────────────────┐
│  Deduction Specialist                   │
│  Baca observasi → deduksi fakta baru    │
│  Update Peer Card dengan fakta stabil   │
└─────────────────────────────────────────┘
┌─────────────────────────────────────────┐
│  Induction Specialist                   │
│  Temukan pola dari banyak observasi     │
│  Buat generalisasi → simpan sebagai     │
│  observasi inductive baru               │
└─────────────────────────────────────────┘
         ↓
Hapus observasi redundan
         ↓
Vector store lebih bersih, Peer Card lebih akurat
```

---

### Dua Specialist Dream

Dream punya dua specialist dengan tugas berbeda, masing-masing bisa pakai model berbeda:

| Specialist | Tugas | Kebutuhan Model |
|---|---|---|
| **Deduction Specialist** | Deduksi fakta dari observasi, update Peer Card dengan fakta biografis stabil | Butuh reasoning yang baik |
| **Induction Specialist** | Temukan pola dari banyak observasi, buat generalisasi | Butuh reasoning yang baik |

---

### Kapan Dream Berjalan?

Dream tidak berjalan terus-menerus — ada dua kondisi yang harus terpenuhi:

1. **Threshold dokumen tercapai** — jumlah observasi baru mencapai `DREAM_DOCUMENT_THRESHOLD` (default 50)
2. **Idle timeout** — tidak ada aktivitas baru selama `DREAM_IDLE_TIMEOUT_MINUTES` (default 60 menit)
3. **Minimum jeda antar dream** — `DREAM_MIN_HOURS_BETWEEN_DREAMS` (default 8 jam) — tidak dream terlalu sering

Ini desain yang cerdas: Dream tidak mengganggu saat user aktif, hanya jalan saat sistem sedang idle.

---

### Contoh Case

**Case 1: Konsolidasi observasi redundan**

> Selama sebulan, user sering menyebut hal yang sama dengan cara berbeda:
> - "saya suka kopi" (minggu 1)
> - "saya penggemar espresso" (minggu 2)
> - "tiap pagi saya minum kopi" (minggu 3)
> - "tidak bisa kerja tanpa kopi" (minggu 4)
>
> Tanpa Dream → 4 observasi terpisah memenuhi vector store.
>
> Dengan Dream → Induction Specialist temukan pola → buat satu observasi inductive: "user sangat bergantung pada kopi, minum setiap pagi" → 4 observasi lama bisa dikonsolidasi → vector store lebih efisien.

**Case 2: Update Peer Card via Dream**

> Deriver sudah simpan 200 observasi tentang user selama 3 bulan. Di antaranya banyak yang menyebut "user bekerja di startup X sebagai backend developer".
>
> Dream jalan → Deduction Specialist baca observasi → kenali ini sebagai fakta biografis stabil → update Peer Card: "Bekerja di startup X sebagai backend developer" → sekarang fakta ini selalu ada di setiap Dialectic call tanpa perlu search.

**Case 3: Dream tidak boleh terlalu sering**

> Tanpa `DREAM_MIN_HOURS_BETWEEN_DREAMS`, Dream bisa jalan setiap jam kalau threshold terus terpenuhi. Ini boros — Dream adalah operasi berat yang memanggil LLM berkali-kali.
>
> Default 8 jam memastikan Dream hanya jalan maksimal 3x sehari — cukup untuk menjaga memori tetap bersih tanpa boros resource.

**Case 4: Aplikasi dengan user sangat aktif**

> User kirim 100 pesan sehari. Dengan `DREAM_DOCUMENT_THRESHOLD=50`, Dream bisa terpicu 2x sehari hanya dari satu user aktif.
>
> Naikkan threshold ke `100` atau `200` untuk user aktif — Dream tetap jalan tapi tidak terlalu sering.

---

### Rekomendasi Model untuk Dream

Dream butuh reasoning yang baik untuk deduksi dan induksi — lebih berat dari Summary tapi tidak perlu sekuat Dialectic level max.

| Model | Provider | Catatan |
|---|---|---|
| `meta/llama-3.3-70b-instruct` | NVIDIA NIM | Recommended — reasoning solid, tool calling bagus |
| `nvidia/llama-3.3-nemotron-super-49b-v1` | NVIDIA NIM | Alternatif NVIDIA-optimized |
| `mistralai/mistral-nemotron` | NVIDIA NIM | Bagus untuk reasoning dan konsolidasi |
| `qwen/qwq-32b` | NVIDIA NIM | Reasoning kuat untuk deduksi kompleks |

> **Catatan:** Dream punya dua model terpisah — `DREAM_DEDUCTION_MODEL_CONFIG` dan `DREAM_INDUCTION_MODEL_CONFIG`. Bisa pakai model yang sama atau berbeda tergantung kebutuhan.

---

### Setting `DREAM_*`

```env
# Master toggle (default: true)
# DREAM_ENABLED=true

# Model untuk Deduction Specialist
DREAM_DEDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_DEDUCTION_MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DREAM_DEDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Model untuk Induction Specialist
DREAM_INDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_INDUCTION_MODEL_CONFIG__MODEL=meta/llama-3.3-70b-instruct
DREAM_INDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Threshold jumlah observasi baru sebelum Dream terpicu (default: 50)
# DREAM_DOCUMENT_THRESHOLD=50

# Idle timeout sebelum Dream boleh jalan (default: 60 menit)
# DREAM_IDLE_TIMEOUT_MINUTES=60

# Minimum jeda antar Dream (default: 8 jam)
# DREAM_MIN_HOURS_BETWEEN_DREAMS=8

# Jenis dream yang dijalankan
# DREAM_ENABLED_TYPES=["omni"]

# Max tool iterations per Dream run (default: 20)
# DREAM_MAX_TOOL_ITERATIONS=20

# Batas token history yang dibaca Dream (default: 16384)
# DREAM_HISTORY_TOKEN_LIMIT=16384

# Thinking (opsional, untuk model yang support)
# DREAM_DEDUCTION_MODEL_CONFIG__THINKING_EFFORT=low
# DREAM_INDUCTION_MODEL_CONFIG__THINKING_EFFORT=low
```

**Tuning berdasarkan skala:**

| Skala | `DOCUMENT_THRESHOLD` | `MIN_HOURS_BETWEEN_DREAMS` | Alasan |
|---|---|---|---|
| Development | 10 | 0 | Cepat lihat hasil Dream saat testing |
| Low traffic | 50 | 8 | Default, sudah balance |
| Medium traffic | 100 | 12 | Kurangi frekuensi Dream |
| High traffic | 200 | 24 | Dream hanya 1x sehari per user |
