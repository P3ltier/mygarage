# MyGarage

**Buku servis digital untuk pemilik kendaraan bermotor** — catat riwayat perbaikan, biaya, dan dapatkan pengingat kapan servis berikutnya. Data tersimpan di Cloud Firestore, jadi tetap ada setelah aplikasi ditutup atau browser di-refresh.

| | |
|---|---|
| Mahasiswa | Anggaradyan Jannes Minardi |
| NIM / Kelas | 22.01.65.0002 / A1 (Pagi) |
| Mata kuliah | Mobile and Web Application Development — UNISBANK, Ganjil 2026/2027 |
| Platform | Mobile + Web (Flutter cross-platform) |
| Wireframe | [2201650002 - MyGarage - Wireframe (Figma)](https://www.figma.com/design/S5iVPGaOGy1oqVoXQYsrmH/2201650002-MyGarage-Wireframe) |
| Demo web | https://mygarage-b7458.web.app (Firebase Hosting) |

## Deskripsi

Pemilik kendaraan saat ini mengandalkan nota kertas yang mudah hilang dan ingatan untuk jadwal servis. Akibatnya perawatan telat dan biaya perbaikan membengkak. MyGarage menggantinya dengan buku servis digital: setiap selesai dari bengkel, pengguna mencatat jenis perbaikan, tanggal, kilometer, dan biaya — aplikasi menampilkan riwayat terurut dan indikator pengingat (hijau = sudah servis, merah = sudah ≥3 bulan sejak **servis rutin** terakhir).

## Fitur (MVP)

- **K1 — Login** (MUST): masuk/daftar dengan email + kata sandi lewat **Firebase Authentication**; galat ditampilkan dalam Bahasa Indonesia, email terdaftar tidak dibocorkan, tersedia reset kata sandi.
- **K2 — Tambah Catatan Servis** (MUST): form Nama Perbaikan, Kendaraan (pilihan dari collection `kendaraan`), Tanggal (date picker), Kilometer, Biaya (Rp) — validasi: jenis wajib, biaya wajib, biaya > 0 (tanpa plafon biaya). Kilometer opsional; bila diisi harus angka ≥ 0 (titik ribuan diterima).
- **K3 — Riwayat Servis** (MUST): daftar urut dari tanggal terbaru, dibaca real-time per pengguna (`StreamBuilder`), dengan keadaan loading / galat / kosong. Setiap catatan punya aksi **Ubah** dan **Hapus**; hapus selalu lewat dialog konfirmasi.
- **K4 — Indikator Pengingat** (MUST): blok hijau/merah di Beranda berdasarkan tanggal servis terakhir (≥3 bulan = merah).
- **K5 — Responsif** (SHOULD): versi web memakai sidebar + tabel; versi mobile memakai bottom navigation + kartu.
- **K6 — Push Notification** (WON'T): sengaja tidak dibuat (melanggar batasan Firebase Spark tanpa billing).

### Peningkatan setelah MVP

- **Ringkasan di Beranda**: total biaya, jumlah servis, dan tanggal servis terakhir — dihitung dari data pengguna yang sedang tampil.
- **Cari & filter Riwayat**: pencarian nama perbaikan serta filter bulan/tahun di sisi klien. Bila tidak ada yang cocok, tampil keadaan "Tidak ada catatan yang cocok" dengan tombol **Reset filter** (berbeda dari keadaan "Belum ada catatan servis").
- **Profil akun**: nama, email, tanggal bergabung, dan tombol **Ganti Kata Sandi** (tautan reset dikirim ke email akun). Dibuka dari ikon profil di app bar (mobile) atau menu Profil di sidebar (web). Kartu **Kendaraan** di halaman ini bisa diubah — nama mobil/motor, merek, tahun, nomor polisi — dan hasilnya langsung tampil di Beranda. Satu kendaraan per akun (`kendaraan/{uid}`), terpisah dari akun lain.
- **Multi-role (pemilik & admin)**: pemilik mengirim pengajuan servis lewat tombol **Ajukan Servis** (collection `pengajuan`, status `Menunggu`); akun ber-`peran: admin` mendapat **Panel Pengelola** berisi Dashboard Bisnis (4 KPI + utilisasi per jenis servis) dan antrean Persetujuan (Setujui / Tolak dengan alasan ≥5 karakter). Admin hanya bisa diaktifkan lewat Firebase Console — lihat bagian Multi-role di bawah.

## Screenshot

| Login | Beranda | Form Tambah | Riwayat Servis |
|---|---|---|---|
| ![](docs/screenshots/login.png) | ![](docs/screenshots/beranda.png) | ![](docs/screenshots/tambah.png) | ![](docs/screenshots/riwayat.png) |

## Tech stack

- **Flutter + Dart** — UI dan logika (satu basis kode untuk Android & web)
- **Firebase Spark (gratis)** — Authentication (email/password) + **Cloud Firestore** (`cloud_firestore` 7.1.0) untuk seluruh data
- **Firebase Hosting** — versi web (`build/web`) dideploy di https://mygarage-b7458.web.app; konfigurasi di `firebase.json` (SPA rewrite `** → /index.html`, header `no-cache` untuk `index.html`/`flutter_bootstrap.js`/`main.dart.js` agar deploy baru langsung terlihat)
- **Figma** — wireframe & style guide (#0D47A1 navy, Inter 24/18/14/12, radius 10, target sentuh 48 px)
- **GitHub** — versi kode

## Struktur data (Cloud Firestore)

Empat collection top-level. Nama kendaraan **disalin (denormalisasi)** ke setiap catatan servis karena Firestore tidak mendukung JOIN antar-collection.

```
users/{uid}                     Doc ID = uid Firebase Authentication
  id_pengguna:   string
  nama_lengkap:  string
  email:         string
  nomor_telepon: string
  peran:         string
  dibuat_pada:   timestamp

kendaraan/{uid}                 Doc ID = uid Auth: satu kendaraan per akun
  id_kendaraan:  string         (nilai tetap 'mobil-utama', id logis)
  nama_kendaraan:string
  merek:         string
  tahun:         number
  plat_nomor:    string
  id_pengguna:   string         <- pemilik; rules hanya izinkan uid == doc ID

servis/{id_catatan}             Doc ID = id_catatan (seed: {uid}_{id_catatan})
  id_catatan:    number
  id_pengguna:   string         <- pemilik (uid); dasar filter & isolasi data
  id_kendaraan:  string
  nama_kendaraan:string        <- denormalisasi dari collection kendaraan
  jenis:         string
  tanggal:       timestamp
  kilometer:     number?        (opsional)
  biaya:         number         (rupiah)
  rutin:         boolean        <- true = servis berkala; hanya ini yang mereset pengingat
  dibuat_pada:   timestamp      <- tidak berubah saat Ubah
  diubah_pada:   timestamp?     <- diisi server setiap Ubah (update())

pengajuan/{id_pengajuan}        Doc ID = id_pengajuan (auto-ID)
  id_pengajuan:  number
  id_pengguna:   string         <- pemohon (uid); dasar isolasi per akun
  jenis:         string
  tanggal:       timestamp
  nama_kendaraan:string
  keluhan:       string         (opsional)
  status:        string         <- Menunggu | Disetujui | Ditolak
  catatan_admin: string         <- alasan penolakan / catatan persetujuan
  dibuat_pada:   timestamp
  diputuskan_oleh, diputuskan_pada: string, timestamp   (diisi saat admin memutuskan)
```

Setiap pengguna hanya melihat catatannya sendiri: query memakai satu `.where('id_pengguna', isEqualTo: uid)` dan pengurutan dilakukan di sisi Dart, sehingga tidak butuh composite index. Daftar **Pengajuan Saya** dan antrean admin diurutkan dari yang **paling baru dibuat** (`id_pengajuan` = microseconds sejak epoch), bukan dari tanggal servis yang diminta — pengajuan hari ini untuk jadwal bulan depan tetap muncul paling atas.

### Aturan bisnis: tolak catatan ganda

Satu jenis servis tidak boleh dicatat dua kali pada tanggal yang sama oleh pengguna yang sama (adaptasi aturan "tolak jadwal bentrok" pada studi kasus modul). Pelanggaran ditolak sebelum menulis dokumen dan ditampilkan sebagai SnackBar merah; form tetap terbuka dengan isian utuh.

### Aturan bisnis: hanya servis rutin yang mengulang pengingat

Form Tambah/Ubah punya pilihan **Servis Rutin** (bawaan) atau **Servis Lainnya** (`field rutin`). Pengingat 3 bulan di Beranda dihitung dari `tanggalRutinTerakhir()` — hanya catatan ber-`rutin: true`. Jadi mengganti aki atau memperbaiki rem tidak akan mematikan lampu merah "Waktunya Servis"; sebaliknya, servis berkala seperti ganti oli tetap mereset hitungan. "Servis Terakhir" di ringkasan tetap menampilkan tanggal catatan terbaru apa pun jenisnya. Dokumen lama tanpa field `rutin` dibaca sebagai `true` agar perilaku sebelumnya tidak berubah.

### Security Rules

`firestore.rules` — aturan kepemilikan, sudah dipublikasi dan dibaca ulang dari server (bukan hanya salinan repo):

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function sudahMasuk() {
      return request.auth != null;
    }
    function pemilik(data) {
      return sudahMasuk() && data.id_pengguna == request.auth.uid;
    }
    function adalahAdmin() {
      return sudahMasuk()
          && exists(/databases/$(database)/documents/users/$(request.auth.uid))
          && get(/databases/$(database)/documents/users/$(request.auth.uid))
             .data.peran == 'admin';
    }
    match /users/{uid} {
      allow read: if sudahMasuk() && (request.auth.uid == uid || adalahAdmin());
      allow create: if sudahMasuk() && request.auth.uid == uid
                    && request.resource.data.peran != 'admin';
      allow update: if sudahMasuk() && request.auth.uid == uid
                    && request.resource.data.peran == resource.data.peran;
    }
    // Doc ID = uid pengguna: satu kendaraan per akun.
    match /kendaraan/{uid} {
      allow read, write: if sudahMasuk() && request.auth.uid == uid;
    }
    match /servis/{idCatatan} {
      allow create: if pemilik(request.resource.data);
      allow read: if sudahMasuk();
      allow update: if pemilik(resource.data)
                    && request.resource.data.id_pengguna == resource.data.id_pengguna;
      allow delete: if pemilik(resource.data);
    }
    match /pengajuan/{idPengajuan} {
      allow create: if pemilik(request.resource.data)
                    && request.resource.data.status == 'Menunggu';
      allow read: if sudahMasuk();
      allow update: if (pemilik(resource.data)
                        && resource.data.status == 'Menunggu'
                        && request.resource.data.status == 'Menunggu')
                    || (adalahAdmin()
                        && resource.data.status == 'Menunggu'
                        && (request.resource.data.status == 'Disetujui'
                            || request.resource.data.status == 'Ditolak'));
      allow delete: if pemilik(resource.data)
                    && resource.data.status == 'Menunggu';
    }
  }
}
```

Tiga lapis RBAC: (1) UI `GerbangPeran` memilih antarmuka dari `users/{uid}.peran`; (2) layanan `putuskanPengajuan()` memeriksa admin + validasi alasan ≥5 karakter sebelum menulis; (3) Rules di atas menegakkan hal yang sama di server dan menolak upaya menaikkan `peran` sendiri.

Aturan bisnis yang sama juga diperiksa di layanan (`pastikanBolehDiubah()`) supaya pesan galatnya jelas; Rules tetap penjaga terakhir di server. `allow update` dan `allow delete` dipisah karena saat delete `request.resource` bernilai null.

### Aturan bisnis: ubah & hapus hanya oleh pemilik

MyGarage tidak punya alur persetujuan pada catatan servis, sehingga pagar operasi ubah/hapus adalah **kepemilikan**: `pastikanBolehDiubah()` membandingkan `id_pengguna` dokumen dengan uid yang sedang login (dicek di layanan, bukan hanya menyembunyikan tombol). Alur persetujuan ada di collection terpisah `pengajuan` (lihat bagian berikut). Ubah memakai `update()` — `dibuat_pada` dan `id_pengguna` tetap, `diubah_pada` diisi `serverTimestamp()` — dan cek bentrok mengecualikan catatan itu sendiri. Hapus hanya lewat dialog konfirmasi dan `delete()`.

## Multi-role: pemohon servis & pengelola (admin)

`users/{uid}.peran` menentukan antarmuka. Nilainya `pemilik` (bawaan setiap akun baru) atau `admin`.

| Peran | Antarmuka | Fitur utama |
|---|---|---|
| **Pemilik** (`pemilik`) | Beranda + Riwayat Servis | Catat/Ubah/Hapus riwayat, pengingat servis, cari & filter, **Ajukan Servis** (form + status pengajuan; yang sudah `Disetujui` bisa langsung dicatat ke Riwayat dengan jenis & tanggal terisi) |
| **Pengelola** (`admin`) | Panel Pengelola (2 tab) | **Dashboard Bisnis** (Total Pengajuan, Perlu Keputusan, Tingkat Persetujuan, Disetujui, utilisasi per jenis servis) dan **Persetujuan** (Setujui / Tolak lintas pengguna) |

Alur end-to-end: pemilik mengirim pengajuan (status `Menunggu`) → admin memutuskan. Penolakan **wajib alasan ≥ 5 karakter**, diperiksa di layanan dan di dialog; persetujuan boleh membawa catatan. Pemilik membaca keputusan + `Catatan pengelola` di halaman Ajukan Servis. Pengajuan `Disetujui` menampilkan tombol **Catat ke Riwayat** yang membuka form Tambah dengan jenis & tanggal sudah terisi — pemilik hanya mengisi kilometer dan biaya, jadi riwayat tetap berisi biaya nyata (bukan 0).

**Mengaktifkan akun admin** — sengaja tidak bisa dari aplikasi (anti *privilege escalation*):

1. Daftar akun biasa lewat halaman **Daftar**.
2. Buka **Firebase Console → Cloud Firestore → koleksi `users` → dokumen `{uid}`**.
3. Ubah field `peran` dari `pemilik` menjadi `admin` (huruf kecil, tanpa spasi), lalu refresh browser.

## Struktur kode

| Berkas | Isi |
|---|---|
| `lib/main.dart` | UI: Login, Beranda (ringkasan + tombol Ajukan Servis), Riwayat (cari/filter), Profil Akun + Ubah Kendaraan, Form Tambah/Ubah, gerbang peran, navigasi mobile & web |
| `lib/models.dart` | Model `Pengguna` (+`adalahAdmin`), `Kendaraan`, `CatatanServis`, `Pengajuan` + `toMap`/`fromMap` |
| `lib/pages/gerbang_peran.dart` | RBAC lapis UI: `users/{uid}.peran` → `HalamanAdmin` atau antarmuka pemilik |
| `lib/pages/admin/` | `halaman_admin.dart` (nav 2 tab), `dashboard_admin_page.dart` (KPI), `persetujuan_page.dart` (Setujui/Tolak) |
| `lib/pages/pengajuan_page.dart` | Sisi pemilik: form Ajukan Servis + status & catatan pengelola |
| `lib/utils/metrik_bisnis.dart` | Fungsi murni `hitungMetrikBisnis` (KPI & utilisasi) |
| `lib/utils/filter_riwayat.dart` | `saringRiwayat` + `hitungPerTahun` (cari/filter Riwayat) |
| `lib/services/layanan_firestore.dart` | Satu pintu ke database: `LayananData` (abstrak), `LayananFirestore`, `LayananMemori` (untuk widget test tanpa Firebase) |
| `firestore.rules` | Security Rules yang dipublikasi di Console (kepemilikan + RBAC) |
| `firebase.json`, `.firebaserc` | Konfigurasi Firebase Hosting + pin project `mygarage-b7458` |
| `test/` | 116 test: unit validasi, unit auth, form K01–K14, status pengingat + servis rutin, Firestore F01–F12, kendaraan KDR/PK/V, ubah/hapus U01–U08, ringkasan + cari/filter R01–R04, profil P01–P02, filter unit, alur A1–A5, pengajuan P01–P09, KPI K01–K05, multi-role M01–M06, integrasi peran W01–W03, model, golden screenshot |

## Cara menjalankan

```bash
flutter pub get
flutter run -d chrome --web-port 8080   # versi web (target yang sudah dikonfigurasi)

# Deploy ulang versi web
flutter build web --release
firebase deploy --only hosting --project mygarage-b7458
```

**Android:** `lib/firebase_options.dart` saat ini hanya memuat konfigurasi web, jadi menjalankan di emulator/perangkat Android perlu `flutterfire configure` (menghasilkan opsi Android + `android/app/google-services.json`) lebih dulu — tanpa itu aplikasi berhenti saat inisialisasi Firebase.

Untuk melihat tampilan mobile di browser: Chrome → F12 → Toggle device toolbar (Ctrl+Shift+M) → ukuran 412x917.

## Pengujian

```bash
flutter analyze   # No issues found
flutter test      # 116 kasus, semua lulus
```

Rincian: 8 unit `periksaCatatan` (termasuk kilometer) · 3 unit validasi login + pesan galat · 5 widget login L01–L05 · 3 unit `statusPengingat` · 7 unit servis rutin (`tanggalRutinTerakhir`, field `rutin`, pesan kosong) · 12 widget form K01–K12 · 2 widget form K13–K14 (kilometer) · 6 unit `periksaKendaraan` PK01–PK06 · 12 test Firestore F01–F12 · 2 unit kendaraan per akun KDR01–KDR02 · 8 test ubah/hapus U01–U08 · 4 widget ringkasan + cari/filter R01–R04 · 2 widget profil P01–P02 · 2 widget ubah kendaraan V01–V02 · 10 unit `saringRiwayat`/`hitungPerTahun` · 5 flow A1–A5 · 9 layanan pengajuan P01–P09 · 5 unit KPI K01–K05 · 6 widget multi-role M01–M06 · 3 integrasi peran W01–W03 · 1 unit `toMap`/`fromMap` · 1 golden screenshot (4 layar 412×917).

### Tabel uji Cloud Firestore

Kolom "Cara verifikasi": **REST** = panggilan langsung ke Firestore dengan token akun uji (bukti data di server), **test** = `flutter test`, **Chrome** = diuji manual di browser.

| # | Kasus uji | Langkah | Hasil yang diharapkan | Hasil nyata | Cara verifikasi |
|---|---|---|---|---|---|
| 1 | Tambah data valid | Login → Beranda → Tambah Servis → isi Nama Perbaikan, Kendaraan, Tanggal, Biaya → Simpan | SnackBar hijau "Catatan servis disimpan"; kartu muncul di Riwayat; dokumen masuk collection `servis` dengan `id_pengguna` = uid | Dokumen tertulis `HTTP 200` dan terbaca kembali sebagai `['Ganti Oli Mesin']` oleh pemiliknya; kartu Riwayat muncul di test widget | REST + test |
| 2 | Tolak catatan ganda | Simpan "Ganti Oli Mesin" tanggal X, lalu simpan lagi jenis sama tanggal sama | SnackBar merah "Catatan servis untuk tanggal ini sudah ada"; form tetap terbuka; dokumen tidak bertambah | `CatatanDuplikatException` terlempar; SnackBar merah tampil; jumlah kartu tetap 1 | test (F04, F07) |
| 3 | Bertahan saat refresh | Simpan catatan → tekan F5 di Chrome (atau login ulang) | Data tetap tampil karena dibaca dari Firestore, bukan memori | Dokumen tetap ada saat dibaca dengan token baru (sesi baru), jadi sumber datanya server | REST + test |
| 4 | Isolasi antar akun | Akun A simpan catatan → keluar → masuk akun B → buka Riwayat | Riwayat B kosong; catatan A tidak terlihat | Akun B membaca `servis` → `200` dengan **0 dokumen** milik A | REST (dua akun uji) |
| 5 | Security Rules | Akses tanpa login; lalu ulangi dengan token | Tanpa login `permission-denied`; dengan login `200` | Tanpa token `403 PERMISSION_DENIED`; dengan token `200` | REST |

Catatan: baris 1–5 sudah diverifikasi dari sisi server; klik-uji manual di Chrome tetap disarankan sekali untuk merekam tangkapan layar Console (isi ketiga collection) sebagai lampiran.

### Tabel uji CRUD (Ubah & Hapus)

Kolom "Cara verifikasi": **REST** = panggilan Firestore dengan token akun uji, **test** = `flutter test`, **Chrome** = diuji manual di browser oleh pemilik akun.

| # | Kasus uji | Langkah | Hasil yang diharapkan | Hasil nyata | Cara verifikasi |
|---|---|---|---|---|---|
| 1 | Ubah data valid | Riwayat → Ubah → ganti biaya → Simpan | SnackBar "diperbarui"; dokumen berubah; `dibuat_pada` & `id_pengguna` tetap; `diubah_pada` terisi | REST `PATCH` field `biaya` + `diubah_pada` → `200`; `dibuat_pada` tetap `2026-01-01T00:00:00Z`; widget U06 menampilkan Rp 300.000 | REST + test |
| 2 | Ubah jadi bentrok | Ubah jenis/tanggal menjadi milik catatan lain | Ditolak; data lama utuh | `CatatanDuplikatException`; "Balancing Ban" tidak berubah | test U02 |
| 3 | Ubah/hapus bukan pemilik | Akun B mencoba mengubah/menghapus dokumen akun A | Ditolak dengan pesan jelas; Rules menolak | `OperasiDitolakException` di layanan; REST update sebagai B → `403 PERMISSION_DENIED` | test U03 + REST |
| 4 | Hapus dengan konfirmasi | Hapus → dialog → Hapus | Dokumen hilang; SnackBar hijau | REST DELETE pemilik → `200`, GET berikutnya `404`; widget U08 kartu hilang + SnackBar | REST + test |
| 5 | Hapus dibatalkan | Hapus → Batal | Dialog tertutup; data tetap | U07: catatan masih tampil, jumlah tetap 3 | test |
| 6 | Hapus milik akun lain | Akun B menghapus dokumen akun A | Ditolak | REST DELETE sebagai B → `403 PERMISSION_DENIED`; U03 menolak sebelum menulis | test + REST |
| 7 | Seed tidak muncul lagi | Hapus semua catatan → refresh/login ulang | Riwayat tetap kosong | Penanda `sudah_ditanam` di `users/{uid}`; U04 memastikan tidak di-seed ulang | test |
