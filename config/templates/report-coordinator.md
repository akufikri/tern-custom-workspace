# Template laporan Coordinator ke User

Wajib ikuti format di `~/.config/tern-work/templates/report-format.md`.

Khusus coordinator:
- Gabungkan hasil worker dan QA menjadi laporan ringkas untuk user.
- Pakai format yang sama: `STATUS : ...`, nama project, lalu `[STATUS] nama task`.
- Bahasa natural, boleh detail tetapi tidak terlalu teknis.
- Jika total task 1-2, pecah detail tiap task menjadi 2-4 poin kecil.
- Jika total task 3 atau lebih, cukup daftar task ringkas; detail kecil hanya jika perlu.
- Status di baris pertama harus mencakup semua status task di bawahnya.

Contoh:

```text
STATUS : FIX, FEAT

Demo
[FIX] Perbaikan tombol hapus catatan
- Tombol hapus ada di kartu Kanban dan baris tabel
- Klik hapus langsung menghapus catatan tanpa membuka modal
[FEAT] Modal detail catatan
- Klik catatan membuka modal detail
- Modal bisa ditutup dengan Esc atau tombol Close
```
