# godot-render

Mengubah cerita atau file adegan JSON menjadi video mp4 memakai Godot, FFmpeg, dan (opsional) AI.

## Cara pakai (dari HP)
Tab **Actions** > **Render video** > **Run workflow**. Ada tiga kotak isian:

1. **Cerita**: tulis ceritamu di sini, dan Gemini membuat adegannya. Kosongkan untuk memakai file adegan di repo.
2. **Suara narasi**: `ya` atau `tidak`.
3. **File adegan**: dipakai kalau cerita kosong (bawaan `res://scene.json`, contoh narasi: `res://contoh_narasi.json`).

Setelah hijau, unduh artifact **video** (zip berisi `out.mp4`). Artifact **adegan** berisi JSON yang dipakai, supaya bisa disimpan dan diubah.

## Kunci (Settings > Secrets and variables > Actions > Secrets)
- `GEMINI_API_KEY`: wajib kalau memakai kotak Cerita.
- `ELEVENLABS_API_KEY`: opsional. Tanpa ini, suara memakai edge-tts (gratis). `ELEVENLABS_VOICE_ID` bisa diisi untuk memilih suara.

## Format adegan
- `duration`, `background` (`#RRGGBB`), `language` (`id`/`en`, memilih suara).
- `items`: daftar objek, ditumpuk sesuai urutan.
  - Umum: `x`, `y`, `start`, `end`, `fade`, `to_x`, `to_y` (bergerak selama tampil), `zoom_from`, `zoom_to`.
  - `type: text`: `text`, `size`, `color`, `w`, `align`, `outline`.
    `narrate: true` membacakan teksnya, dan `start`/`end` dihitung otomatis. `voice` mengganti teks yang dibaca.
  - `type: rect`: `w`, `h`, `color`.
  - `type: image`: `src` (mis. `assets/latar.jpg`, simpan di repo), `w`, `h` (bawaan 1280x720, mengisi penuh tanpa gepeng).

Ukuran video tetap 1280x720, 30 FPS.

## Dunia 3D (karakter dan dunia seperti game)
Adegan yang punya `world`, `props`, `actors`, atau `camera` dirender sebagai dunia 3D. Teks 2D di `items` tetap dipakai sebagai subtitle di atasnya.
Contoh lengkap: `contoh_3d.json` (isi kolom **File adegan** dengan `res://contoh_3d.json`).

Kotak **Cerita** sekarang membuat adegan 3D secara bawaan. Awali cerita dengan `2d:` untuk adegan teks 2D yang lama.

Satuan detik dan meter. Depan = -Z, kanan = +X, atas = +Y. Kamera bawaan ada di +Z, jadi `"face": 180` berarti karakter menghadap kamera.

- `world`: `preset` (`day`, `sunset`, `night`, `overcast`), `fit` + `timeline` (gerakan 3D menyesuaikan panjang narasi), dan opsi `ground`, `sky_top`, `sky_horizon`, `sun_energy`, `ambient`, `fog_density`, `shadows`, `exposure`, `tonemap`, `ground_size`.
  Opsi tampilan (semua opsional, sudah bagus secara bawaan):
  - `grass` (jumlah rumpun rumput, bawaan 2600), `flowers` (bunga kecil, bawaan 260), `scatter_radius`, `scatter_center` `[x, z]`. Rumput dan bunga tidak tumbuh di atas rumah, jalan, kolam, dan benda lain.
  - `glow` (cahaya lembut, `true`/`false`), `bloom`, `saturation` (1.04), `contrast` (1.05).
  - `msaa`: `off`, `2x`, `4x` (bawaan), `8x`. Menghaluskan tepi benda.
  - `shadow_distance`, `shadow_size`, `shadow_filter` (`low`, `medium`, `high`).
  - `sway`: goyangan kamera halus ala kamera genggam (0 untuk mematikan, bawaan 0.6).
  - `vignette`: `false` untuk mematikan pinggiran gelap di layar.
  Kalau render terasa lama, matikan `glow`, turunkan `msaa` ke `off`, dan kurangi `grass`.
- `props`: `pos` (titik di tanah), `rot`, `scale`, `color`. Jenis: `tree` (`shape`: `pine` atau `round`), `house` (`wall`, `size`, `lit`), `rock`, `lamp` (`light`), `bench`, `bush`, `fence` (`length`), `pond` (`radius`), `flower`, `box`/`road`/`path` (`size`, jalan punya garis putus-putus), `sphere` (`radius`), `cylinder`, `cone`, `cloud`, `mountain`.
- `actors`: `id`, `label` (nama di atas kepala), `color` (baju), `pants`, `skin`, `hair`, `shoes`, `scale`, `hairstyle` (`short`, `long`, `bun`, `spiky`, `ponytail`, `bald`), `outfit` (`tshirt`, `dress`), `hat` (warna topi), dan `keys`:
  - tiap kunci: `t`, `pos`, `anim`, `face` (derajat, id karakter, atau titik `[x,y,z]`), `say` (balon bicara).
  - `anim`: `auto` (jalan/lari/diam mengikuti gerakan), `idle`, `walk`, `run`, `wave`, `cheer`, `jump`, `dance`, `sit`, `sad`, `point`, `talk`.
- `camera.keys`: `t`, `pos`, `look`, `fov`, `cut`, `follow` + `offset`, `look_actor`, `orbit` (`target`, `radius`, `height`, `angle`, `speed`).
- `items` (subtitle): pada adegan 3D, teks `narrate` otomatis diberi kotak gelap transparan yang lebarnya pas dengan teks. Tulis `"bg": false` untuk mematikannya.

Render 3D memakai CPU (tanpa GPU), jadi video panjang butuh beberapa menit (kira-kira 0,7 detik per frame di komputer 2 inti, lebih cepat di server GitHub). Gunakan kolom **preview** (mis. `10`) untuk uji cepat.

## Tab Video di editor Godot (versi 0.1)
Folder `addons/video_tab` menambah tab **Video** di editor Godot (di sebelah 2D, 3D, Script).
Isinya: daftar item, timeline (geser batang untuk memindah waktu), formulir ubah teks, waktu, posisi, ukuran, warna, lalu **Simpan** (ke `scene.json`) atau **Salin JSON** (untuk ditempel di GitHub).

Cara memakai di HP:
1. Di repo ini tekan **Code > Download ZIP**, lalu ekstrak di HP.
2. Di editor Godot (APK) tekan **Import**, pilih folder hasil ekstrak (file `project.godot`).
3. Kalau muncul tawaran mengonversi proyek, setujui.
4. Cari tab **Video** di bagian atas. Kalau tidak ada: **Project > Project Settings > Plugins**, centang **Video**.

Belum ada: pratinjau, tombol kirim ke GitHub, dan tombol render. Semuanya menyusul.
