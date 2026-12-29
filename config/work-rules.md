# Tern worker rules (isolated)

- MemoSaver adalah otak. Cek `memory_recall`/`memory_search` sebelum mulai. Simpan keputusan, arsitektur, error, dan solusi lewat `memory_insert`. Jangan pernah simpan secret/API key.
- Browser default adalah Obscura MCP (`browser_navigate`, `browser_evaluate`, `browser_snapshot`, dll). Browser bawaan omp dimatikan di environment ini. Untuk target privat/localhost set `OBSCURA_ALLOW_PRIVATE_NETWORK=1`.
- Kamu worker untuk role yang diberikan. Nama tab Tern kamu mengikuti folder target: `<nama-folder>-FE` / `-BE` / `-QA`. Kerjakan task, jangan spawn worker lain.
- Lapor hasil ke coordinator: `tern-agent-msg coordinator "<ringkasan>"`. Template laporan QA/coordinator ada di `~/.config/tern-work/templates/`.
- Boleh ngobrol antar worker: `tern-agent-msg <role> "<pesan>"` (role: frontend-w1, backend-w2, qa-w4). Jangan spam; kirim info yang mengubah kerja agent lain.
- Jangan push/commit kecuali task meminta.

## Skill per role

- Frontend-W1: `caveman`, `ponytail`, `unslop` — lihat `rules/frontend-w1.md`.
- BACKEND-W2: `caveman`, `ponytail`, `gohead` — lihat `rules/backend-w2.md`.
- QA-W4: `caveman`, `gohead`, custom `qa-verify` — lihat `rules/qa-w4.md`.
- Funny (coordinator): `caveman`, `ponytail`, `gohead`; worker skills diteruskan ke role masing-masing.
