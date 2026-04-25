# Rekomendasi Free Model NVIDIA NIM untuk Honcho

Dokumen ini berisi saran pemilihan model dari NVIDIA NIM berdasarkan kebutuhan masing-masing komponen Honcho.
Semua model di sini tersedia via `https://integrate.api.nvidia.com/v1` dengan transport `openai`.

> **Catatan penting:** Model yang tidak ada di daftar info (seperti `meta/llama-3.3-70b-instruct`, `meta/llama-3.1-8b-instruct`, dll) tidak berarti tidak tersedia — daftar ini hanya mencerminkan file info yang ada di folder ini. Selalu cek ketersediaan free tier terbaru di https://build.nvidia.com.

---

## Ringkasan Kebutuhan per Komponen Honcho

| Komponen | Kebutuhan Utama | Tipe Model |
|---|---|---|
| Deriver | Tool calling wajib, ekstraksi fakta akurat | LLM dengan function calling |
| Dialectic minimal/low | Tool calling, cepat, murah | LLM ringan dengan function calling |
| Dialectic medium/high | Tool calling, reasoning lebih dalam | LLM menengah dengan function calling |
| Dialectic max | Tool calling, reasoning terkuat | LLM besar dengan function calling |
| Summary | Summarization teks, tidak perlu tool calling | LLM ringan |
| Dream | Reasoning untuk deduksi/induksi, tool calling | LLM dengan reasoning bagus |
| Embedding | Konversi teks ke vector | Embedding model |

---

## LLM — Untuk Deriver, Dialectic, Dream

### Tier 1 — Ringan & Cepat (Deriver, Dialectic minimal/low, Summary)

Model kecil yang cukup untuk tugas sederhana. Hemat biaya, latency rendah.

#### `mistralai/mistral-nemotron`
```env
MODEL_CONFIG__MODEL=mistral-nemotron
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Mistral AI |
| Parameters | 12B |
| Context | 128K |
| Tool Calling | ✅ Function calling support |
| Kelebihan | Ringan, multilingual, function calling solid |
| Cocok untuk | Deriver, Dialectic minimal/low, Summary |

---

#### `nvidia/nemotron-mini-4b-instruct`
```env
MODEL_CONFIG__MODEL=nvidia/nemotron-mini-4b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | NVIDIA |
| Parameters | 4B |
| Context | 4K |
| Tool Calling | ✅ Function calling |
| Kelebihan | Sangat ringan, cocok untuk on-device atau low-resource |
| Kekurangan | Context window kecil (4K) — tidak cocok untuk session panjang |
| Cocok untuk | Summary, Dialectic minimal (jawaban pendek) |

> **Perhatian:** Context 4K sangat terbatas. Jika session history panjang, model ini akan overflow. Hanya pakai untuk use case yang benar-benar pendek.

---

#### `google/gemma-2-2b-it`
```env
MODEL_CONFIG__MODEL=google/gemma-2-2b-it
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Google |
| Parameters | 2.6B |
| Context | 4K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Sangat ringan |
| Kekurangan | Context 4K, tool calling tidak terkonfirmasi |
| Cocok untuk | Summary saja — jangan pakai untuk Deriver/Dialectic sebelum test tool calling |

---

### Tier 2 — Menengah (Deriver, Dialectic medium/high, Dream)

Balance antara kualitas dan biaya. Reasoning lebih baik, tool calling lebih reliable.

#### `abacusai/dracarys-llama-3_1-70b-instruct` ⭐ Recommended
```env
MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | AbacusAI |
| Parameters | 70B |
| Context | 131K |
| Tool Calling | ✅ Function calling (eksplisit di features) |
| Kelebihan | 70B dengan function calling solid, context 131K, code generation finetune |
| Cocok untuk | **Deriver** (primary recommendation), Dialectic medium/high, Dream |

Ini salah satu pilihan terkuat dari daftar ini untuk Deriver — 70B dengan function calling yang eksplisit dikonfirmasi.

---

#### `mistralai/mistral-medium-3-instruct`
```env
MODEL_CONFIG__MODEL=mistral-medium-3-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Mistral AI |
| Parameters | tidak disebutkan |
| Context | 128K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Enhanced reasoning, long context |
| Cocok untuk | Dialectic medium/high, Dream — test tool calling dulu |

---

#### `upstage/solar-10_7b-instruct`
```env
MODEL_CONFIG__MODEL=upstage/solar-10_7b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Upstage |
| Parameters | 10.7B |
| Context | 4K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Instruction-following bagus |
| Kekurangan | Context 4K sangat terbatas |
| Cocok untuk | Summary saja karena context kecil |

---

### Tier 3 — Besar & Kuat (Dialectic max, Dream kompleks)

Model besar untuk reasoning mendalam. Mahal tapi kualitas terbaik.

#### `moonshotai/kimi-k2-instruct` ⭐ Recommended untuk Dialectic max
```env
MODEL_CONFIG__MODEL=kimi-k2-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Moonshot AI |
| Parameters | 1T total / 32B active (MoE) |
| Context | 128K |
| Tool Calling | ✅ Tool utilization (eksplisit di features) |
| Kelebihan | MoE 384 experts, agentic coding, tool use — efisien karena hanya 32B active |
| Cocok untuk | **Dialectic max**, Dream deduction/induction |

MoE berarti biaya komputasi setara 32B meskipun total parameter 1T — kualitas besar, biaya lebih efisien.

---

#### `moonshotai/kimi-k2-instruct-0905`
```env
MODEL_CONFIG__MODEL=kimi-k2-instruct-0905
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Moonshot AI |
| Parameters | 1T total / 32B active (MoE) |
| Context | 128K |
| Tool Calling | ✅ Tool use (eksplisit di features) |
| Kelebihan | Versi terbaru Kimi K2, agentic capabilities |
| Cocok untuk | Dialectic max, Dream |

---

#### `deepseek-ai/deepseek-v3_1-terminus`
```env
MODEL_CONFIG__MODEL=deepseek-v3_1-terminus
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | DeepSeek AI |
| Parameters | 685B total / 37B active (MoE) |
| Context | 128K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Enhanced agent capabilities, MIT license, MoE efisien |
| Cocok untuk | Dialectic max, Dream — test tool calling dulu |

---

#### `deepseek-ai/deepseek-v3_2`
```env
MODEL_CONFIG__MODEL=deepseek-v3_2
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | DeepSeek AI |
| Parameters | 685B total / 37B active (MoE) |
| Context | 128K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Multi-Token Prediction, MIT license |
| Cocok untuk | Dialectic max — test tool calling dulu |

---

#### `stepfun-ai/step-3.5-flash`
```env
MODEL_CONFIG__MODEL=stepfun-ai/step-3.5-flash
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | StepFun AI |
| Parameters | 196B total / 11B active (MoE) |
| Context | 256K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Throughput tinggi (350 tok/s), context 256K, Apache 2.0 |
| Cocok untuk | Dialectic high/max jika tool calling terkonfirmasi |

---

#### `bytedance/seed-oss-36b-instruct`
```env
MODEL_CONFIG__MODEL=seed-oss-36b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | ByteDance |
| Parameters | 36B |
| Context | 512K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Context 512K terpanjang di daftar ini, Apache 2.0 |
| Cocok untuk | Dialectic dengan session history sangat panjang — test tool calling dulu |

---

### Model dengan Reasoning Khusus (Dream)

#### `mistralai/magistral-small-2506`
```env
MODEL_CONFIG__MODEL=magistral-small-2506
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | Mistral AI |
| Parameters | 24B |
| Context | 128K |
| Tool Calling | ❓ Tidak dikonfirmasi di info model |
| Kelebihan | Reasoning model khusus, bisa deploy di RTX 4090 |
| Cocok untuk | Dream deduction/induction — reasoning-focused |

---

## Embedding — Untuk EMBEDDING_MODEL_CONFIG

Embedding model tidak butuh tool calling. Yang penting: dimensi vector harus konsisten dari awal.

### `nvidia/nv-embed-v1` ⭐ Recommended
```env
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=nvidia/nv-embed-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
EMBEDDING_VECTOR_DIMENSIONS=4096
VECTOR_STORE_DIMENSIONS=4096
```
| Spesifikasi | Detail |
|---|---|
| Provider | NVIDIA |
| Parameters | 7.1B |
| Context | 32K |
| Output | Embeddings |
| MTEB Score | 69.32 |
| Kelebihan | Latent-Attention pooling, MTEB score tinggi, context 32K |
| Kekurangan | Dimensi perlu dicek — set `EMBEDDING_VECTOR_DIMENSIONS` sesuai output model |

> **Penting:** Cek dimensi output model ini sebelum deploy. Set `EMBEDDING_VECTOR_DIMENSIONS` dan `VECTOR_STORE_DIMENSIONS` sesuai, lalu **jangan ganti** selama production.

---

### `nvidia/llama-3_2-nemoretriever-300m-embed-v1`
```env
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=llama-3_2-nemoretriever-300m-embed-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | NVIDIA |
| Parameters | 300M |
| Context | 8192 token |
| Output | Embeddings |
| Kelebihan | Ringan, multilingual 26 bahasa, cocok untuk teks multibahasa |
| Cocok untuk | Aplikasi multilingual, resource terbatas |

---

### `nvidia/nv-embedcode-7b-v1`
```env
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=nv-embedcode-7b-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```
| Spesifikasi | Detail |
|---|---|
| Provider | NVIDIA |
| Parameters | 7B |
| Input | Text + Code |
| Output | Embeddings |
| Kelebihan | Dioptimalkan untuk code retrieval |
| Cocok untuk | Aplikasi Honcho yang banyak handle percakapan tentang kode/programming |

---

## Rekomendasi Setup Lengkap

### Setup Minimal (semua satu model, paling simpel)

```env
# Satu model untuk semua komponen
MODEL_CONFIG__TRANSPORT=openai
MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
LLM_OPENAI_API_KEY=nvapi-xxxx

# Embedding
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=nvidia/nv-embed-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```

---

### Setup Optimal (model berbeda per komponen, hemat biaya)

```env
LLM_OPENAI_API_KEY=nvapi-xxxx

# Deriver — tool calling solid, 70B
DERIVER_MODEL_CONFIG__TRANSPORT=openai
DERIVER_MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
DERIVER_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Summary — ringan, tidak perlu tool calling
SUMMARY_MODEL_CONFIG__TRANSPORT=openai
SUMMARY_MODEL_CONFIG__MODEL=mistral-nemotron
SUMMARY_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Dialectic — strategi multi-level
DIALECTIC_LEVELS__minimal__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__minimal__MODEL_CONFIG__MODEL=mistral-nemotron
DIALECTIC_LEVELS__minimal__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__low__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__low__MODEL_CONFIG__MODEL=mistral-nemotron
DIALECTIC_LEVELS__low__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__medium__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__medium__MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
DIALECTIC_LEVELS__medium__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__high__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__high__MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
DIALECTIC_LEVELS__high__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DIALECTIC_LEVELS__max__MODEL_CONFIG__TRANSPORT=openai
DIALECTIC_LEVELS__max__MODEL_CONFIG__MODEL=kimi-k2-instruct
DIALECTIC_LEVELS__max__MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Dream — reasoning bagus
DREAM_DEDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_DEDUCTION_MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
DREAM_DEDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

DREAM_INDUCTION_MODEL_CONFIG__TRANSPORT=openai
DREAM_INDUCTION_MODEL_CONFIG__MODEL=dracarys-llama-3_1-70b-instruct
DREAM_INDUCTION_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1

# Embedding
EMBEDDING_MODEL_CONFIG__TRANSPORT=openai
EMBEDDING_MODEL_CONFIG__MODEL=nvidia/nv-embed-v1
EMBEDDING_MODEL_CONFIG__OVERRIDES__BASE_URL=https://integrate.api.nvidia.com/v1
```

---

## Model yang TIDAK Cocok untuk Honcho

Model-model berikut ada di daftar tapi **tidak cocok** untuk komponen LLM Honcho:

| Model | Tipe | Alasan Tidak Cocok |
|---|---|---|
| `nvidia/nemotron-3-content-safety` | Safety classifier | Bukan LLM generatif |
| `nvidia/nemotron-content-safety-reasoning-4b` | Safety classifier | Bukan LLM generatif |
| `nvidia/llama-3_1-nemotron-safety-guard-8b-v3` | Safety guard | Bukan LLM generatif |
| `meta/llama-guard-4-12b` | Guardrail | Bukan LLM generatif |
| `nvidia/gliner-pii` | NER/PII detection | Bukan LLM generatif |
| `nvidia/riva-translate-4b-instruct-v1_1` | Translation | Spesifik untuk terjemahan |
| `mistralai/devstral-2-123b-instruct-2512` | Code LLM | Spesifik untuk coding, bukan general reasoning |
| `qwen/qwen3-coder-480b-a35b-instruct` | Code LLM | Spesifik untuk coding |
| `nvidia/usdcode` | USD/3D LLM | Spesifik untuk OpenUSD |
| `moonshotai/kimi-k2-thinking` | Thinking/reasoning | Mode thinking bisa konflik dengan tool calling loop Honcho |
| `nvidia/nv-embedcode-7b-v1` | Embedding (code) | Hanya untuk embedding, bukan LLM |
| `nvidia/nv-embed-v1` | Embedding | Hanya untuk embedding, bukan LLM |
| `nvidia/llama-3_2-nemoretriever-300m-embed-v1` | Embedding | Hanya untuk embedding |
| `nvidia/rerank-qa-mistral-4b` | Reranker | Bukan LLM generatif |
| `meta/esm2-650m` | Biology embedding | Protein sequences, bukan teks |
| `meta/esmfold` | Biology | Protein structure prediction |
| Semua model video/audio/vision | Non-text | Honcho hanya butuh text-in text-out |

---

## Checklist Sebelum Pakai Model Baru

Sebelum set model ke production Honcho, pastikan:

- [ ] Test tool calling dengan script di `honcho-for-beginner.md` section "Cara Test Apakah Model Support Tool Calling"
- [ ] Cek context window model — minimal 8K untuk Deriver, 32K+ lebih baik
- [ ] Cek apakah model tersedia di free tier NVIDIA NIM (cek rate limit)
- [ ] Set `EMBEDDING_VECTOR_DIMENSIONS` dan `VECTOR_STORE_DIMENSIONS` sesuai embedding model yang dipilih
- [ ] Jangan ganti embedding model setelah ada data di production
