# Template laporan wajib

Format dasar:

```text
STATUS : <STATUS1, STATUS2, ...>

<Nama Project>
[<STATUS>] <nama task>
```

Status yang dipakai: `FIX`, `FEAT`, `REFACTOR`, `DOCS`, `TEST`, `CHORE`, `PERF`, `SECURITY`, atau status uppercase lain yang jelas.

Aturan:

1. Bahasa wajib natural. Boleh detail, tetapi jangan terlalu teknis. Tulis seperti menjelaskan hasil kerja ke rekan, bukan seperti dump log.
2. Baris pertama `STATUS : ...` berisi semua status yang muncul di laporan, dipisah koma. Contoh: `STATUS : FIX, FEAT`.
3. Baris nama project memakai nama project yang dikerjakan, contoh `Demo`.
4. Setiap task satu baris dengan format `[STATUS] nama task`. Status task harus salah satu status di baris `STATUS`.
5. Jika total issue/task yang dikerjakan hanya 1 sampai 2 (kurang dari 3), pecah detail tiap task menjadi 2-4 poin kecil yang mudah dibaca.
6. Jika total issue/task 3 atau lebih, cukup daftar task ringkas. Tambahkan detail kecil hanya jika memang penting.
7. Jangan menulis secret, token, atau detail internal yang tidak perlu.
8. Untuk kirim lewat `tern-agent-msg` (newline otomatis diubah jadi spasi), gunakan ` | ` sebagai pemisah baris. Contoh:

```text
STATUS : FIX | Demo | [FIX] Tombol hapus catatan | - Tombol hapus ada di kartu dan tabel | - Klik hapus langsung menghapus catatan | - Catatan lain tetap aman
```

Contoh format multi-baris:

```text
STATUS : FIX

Demo
[FIX] Tombol hapus catatan di Notes
- Tombol hapus muncul di kartu Kanban dan baris tabel
- Klik tombol hapus langsung menghapus catatan tanpa membuka modal
- Catatan lain tetap aman setelah penghapusan
```
