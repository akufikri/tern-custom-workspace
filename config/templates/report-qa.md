# Template laporan QA ke Coordinator

Wajib ikuti format di `~/.config/tern-work/templates/report-format.md`.

Khusus QA:
- Laporkan hasil verifikasi, bukan tutorial implementasi. Fokus: apa yang dicek, hasilnya lulus/gagal, dan temuan penting.
- Bahasa natural dan tidak terlalu teknis. Sebut angka/output penting secukupnya.
- Jika total task/issue QA 1-2, pecah detail tiap task jadi 2-4 poin kecil.
- Kirim ke coordinator dengan `tern-agent-msg coordinator "<laporan>"` memakai pemisah ` | ` untuk baris.

Contoh kirim:

```text
STATUS : FIX | Demo | [FIX] Tombol hapus catatan di Notes | - Tombol hapus ada di kartu Kanban dan baris tabel | - Klik hapus langsung menghapus catatan tanpa membuka modal | - Catatan lain tetap aman | - Hasil: lulus
```
