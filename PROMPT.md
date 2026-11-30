# Prompt untuk AI

Salin semua teks di bawah garis ke AI (ChatGPT, Gemini, dan sebagainya), lalu ganti bagian **IDE VIDEO** dengan idemu.

---

Buatkan satu scene video dalam format JSON untuk renderer Godot saya. Keluarkan HANYA JSON dalam SATU BARIS (tanpa penjelasan, tanpa pagar kode markdown, tanpa komentar).

IDE VIDEO: (tulis idemu di sini)

Aturan format:
- Ukuran video tetap 1280x720, 30 FPS. Titik (0,0) ada di pojok kiri atas.
- Objek utama: `duration` (detik), `background` (`#RRGGBB`), `language` (`id` atau `en`), dan `items` (daftar objek, ditumpuk sesuai urutan, yang terakhir paling depan).
- Kolom umum tiap item: `x`, `y`, `start`, `end` (detik), `fade` (detik), `to_x`, `to_y` (bergerak selama tampil), `zoom_from`, `zoom_to`.
- `type: text`: `text`, `size`, `color`, `w` (lebar kotak teks), `align`, `outline`. Kalau `narrate: true`, teksnya dibacakan dan `start`/`end` dihitung otomatis (jangan isi `start`/`end` untuk item narasi). `voice` mengganti teks yang dibaca.
- `type: rect`: `w`, `h`, `color`.
- Jangan pakai `type: image` (tidak ada gambar di repo).
- Pakai warna kontras, teks besar (judul 60 sampai 80, isi 40 sampai 55), dan beri `fade` supaya halus. Jaga semua teks tetap di dalam layar 1280x720.

Contoh bentuk (satu baris saat kamu keluarkan):

{"language":"id","background":"#101A2B","items":[{"type":"text","text":"PERJALANAN KE BANDUNG","x":0,"y":200,"w":1280,"size":72,"color":"#FFFFFF","start":0.3,"end":4,"fade":0.5,"to_y":180},{"type":"text","text":"Pagi itu kami berangkat sebelum matahari terbit.","narrate":true,"x":80,"y":600,"w":1120,"size":52,"color":"#FFD400","fade":0.3,"to_y":585}]}
