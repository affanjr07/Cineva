# CINEVA — Aplikasi Katalog & Streaming Film Berbasis Mobile

Aplikasi mobile **CINEVA** dikembangkan sebagai proyek akhir mata kuliah **Pemrograman Mobile** (Semester Ganjil T.A. 2026/2027) — Program Studi Ilmu Komputer, Fakultas Ilmu Komputer dan Teknologi Informasi, Universitas Sumatera Utara.

---

## Identitas Kelompok

**Nama Kelompok:** `Kosdli`

| No | Nama Lengkap | NIM |
| :--- | :--- | :--- |
| 1 | **Rendy Januarta** | `241401090` |
| 2 | **Affan Afyga** | `241401141` |
| 3 | **Michael Garcia** | `241401069` |

---

## Tujuan Aplikasi

**CINEVA** bertujuan menghadirkan platform mobile Android terpadu untuk menemukan, mengelola, dan menonton katalog film serta serial secara praktis dengan bantuan kecerdasan buatan (*AI film assistant*).

Secara spesifik, tujuan dibangunnya aplikasi ini meliputi:
1. **Mempermudah eksplorasi tontonan:** Menyediakan satu aplikasi mobile yang menyatukan katalog film trending, populer, rating tertinggi, rilis terbaru, hingga pencarian berdasarkan genre, negara, dan tahun rilis.
2. **Membantu pengguna memilih tontonan secara personal:** Mengatasi kebingungan memilih film (*decision fatigue*) melalui fitur **Cineva AI** dan **Rekomendasi untuk Kamu** yang menyesuaikan riwayat tontonan serta daftar simpanan pengguna.
3. **Menjaga kontinuitas menonton lintas sesi:** Menyinkronkan data akun, bookmark (*Daftarku*), riwayat tontonan (*Lanjutkan Menonton*), riwayat pencarian, dan riwayat chat AI ke cloud (**Supabase**) sehingga progres tontonan tidak hilang saat berganti sesi atau perangkat.
4. **Menjaga keamanan kredensial & konfigurasi:** Memisahkan autentikasi pengguna via **Supabase Auth** (dengan kebijakan *Row Level Security*) dan memindahkan panggilan **Groq LLM API** ke backend proxy server agar API key rahasia tidak tertanam langsung di kode sisi klien.

---

## Fitur-Fitur Aplikasi

### 1. Autentikasi & Manajemen Akun (Supabase Auth)
- **Masuk & Daftar Akun:** Autentikasi email dan kata sandi menggunakan Supabase Auth dengan validasi formulir lengkap.
- **Lupa & Reset Kata Sandi:** Mendukung alur pemulihan akun serta pengubahan kata sandi melalui deep link `cineva://reset-callback`.
- **Panel Akun Slide Drawer:** Menu profil bergaya laci geser kanan-ke-kiri untuk melihat detail akun, mengubah nama tampilan (`Ubah nama`) yang tersinkron ke tabel `public.profiles`, mengganti kata sandi, dan keluar dari akun (`Keluar`).

### 2. Beranda (`HomeScreen`)
- **Video Promo Carousel:** Banner interaktif di bagian atas yang menampilkan cuplikan video promo pilihan (*Laut Bercerita*, *Toy Story 5*, *The Oddyssey*, *Obbsession*) dengan kontrol suara otomatis sesuai visibilitas tab/halaman.
- **Lanjutkan Menonton (*Continue Watching*):** Menampilkan film atau serial yang terakhir ditonton lengkap dengan progres durasi serta episode terakhir.
- **Rekomendasi Personalisasi (`MovieRecommendations`):** Memberikan rekomendasi judul berdasarkan riwayat tontonan dan bookmark pengguna melalui endpoint AI backend.
- **Kurasi Katalog Utama:** Baris horizontal berisi kategori **Sedang tren**, **Film populer**, **Rating tertinggi**, dan **Serial populer**.

### 3. Jelajah Katalog (`ExploreScreen`)
- Menyaring film berdasarkan 3 kategori tab utama: **Genre**, **Negara**, dan **Tahun Rilis**.
- Mendukung pemuatan bertahap (*pagination* / muat lebih banyak) dan status pemuatan/error yang informatif.

### 4. Pencarian Cerdas (`SearchScreen`)
- **Pencarian Real-Time dengan Debounce:** Mengurangi beban request saat pengguna mengetik judul.
- **Filter Tipe Konten:** Menyaring hasil pencarian ke kategori **Semua**, **Film**, atau **Serial**.
- **Pencarian Cepat & Riwayat:** Menyediakan chip genre populer (*Action*, *Drama*, *Comedy*, *Horror*, *Sci-Fi*, *Romance*) dan menyimpan riwayat kata kunci ke cloud (`search_history`).

### 5. Detail Film, Serial & Pemutar Video
- **Detail Film (`MovieDetailScreen`) & Serial (`SeriesDetailScreen`):** Menampilkan poster, sinopsis, rating, genre, daftar server/sumber stream, pemutar trailer (`TrailerPlayer`), bagian **Tontonan serupa**, serta tombol **Bagikan** (`ShareHelper`).
- **Pelacakan Episode Serial:** Pemilihan *Season* dan *Episode* dengan penanda episode yang sudah ditonton serta tombol lanjut cepat ke episode berikutnya.
- **Pemutar Video (`PlayerScreen`):** Memutar stream melalui WebView/player dengan skrip penyaring iklan/popup (*ad-block*) dan penyimpanan otomatis progres durasi menonton ke `watch_history`.

### 6. Asisten Film Cineva AI (`AiScreen`)
- **Terintegrasi Groq LLM via Backend Proxy (`POST /ai/chat`):** Mengingat konteks percakapan sebelumnya dan menyapa pengguna sesuai nama profilnya.
- **Batasan Topik Khusus Film & Series:** Dikonfigurasi khusus membahas rekomendasi, sinopsis, pemeran, urutan nonton, atau tebak judul film/series; pertanyaan di luar dunia film akan ditolak secara sopan, serta respons dibersihkan dari emoji/simbol markdown.
- **Chip Judul Interaktif:** Setiap judul film/series yang direkomendasikan AI dibungkus format `[[Judul Film]]` dan ditampilkan sebagai tombol chip yang dapat diketuk untuk langsung membuka detail atau mencarinya di katalog.
- **Riwayat Percakapan Cloud:** Mendukung banyak sesi obrolan (*New Chat*) yang tersimpan di tabel `chat_conversations`.

### 7. Daftarku & Riwayat (`MyListScreen`)
- **Tab Tersimpan (*Bookmarks*):** Menyimpan daftar film/serial favorit pengguna (`bookmarks`).
- **Tab Riwayat (*Watch History*):** Mencatat waktu tonton terakhir (`Baru saja`, jam/hari lalu), episode terakhir untuk serial, serta opsi hapus riwayat.
- Seluruh data dilindungi **Row Level Security (RLS)** di PostgreSQL Supabase sehingga setiap pengguna hanya dapat mengakses datanya sendiri.

---

## Arsitektur & Teknologi

| Komponen | Teknologi | Peran |
| :--- | :--- | :--- |
| **Aplikasi Mobile** | Flutter (Dart), Material 3 | Antarmuka Android/mobile, state management, video/trailer player |
| **Backend API & AI Proxy** | Node.js, TypeScript, Express, Cheerio, Axios | Scraping metadata/stream katalog film & serial, endpoint `/config`, proxy aman **Groq AI** |
| **Autentikasi & Database** | Supabase (Auth + PostgreSQL + RLS) | Manajemen sesi pengguna dan sinkronisasi data (`profiles`, `bookmarks`, `watch_history`, `chat_conversations`, `search_history`) |
| **Layanan AI** | Groq Chat Completions API | Pemrosesan percakapan asisten film & generator rekomendasi |

---

## Struktur Repository

```text
CINEVA/
├── cineva-flutter/                  # Proyek aplikasi mobile Flutter
│   ├── lib/
│   │   ├── api/                     # Client HTTP API & Groq AI client
│   │   ├── data/                    # Data slide promo beranda
│   │   ├── models/                  # Model data film, serial, stream, riwayat
│   │   ├── screens/                 # Halaman utama (Home, Explore, Search, AI, MyList, Detail, Auth)
│   │   ├── services/                # AppConfig, AuthService, SupabaseConfig
│   │   ├── stores/                  # Store bookmark, watch history, chat, search history
│   │   ├── theme/                   # Konfigurasi tema, warna, tipografi
│   │   ├── utils/                   # Routing animasi, helper trailer & share
│   │   └── widgets/                 # Komponen UI & player video
│   ├── supabase/migrations/         # Skema tabel & kebijakan RLS Supabase
│   └── test/                        # Unit & widget tests Flutter
└── lk21-api/                        # Backend Express + TypeScript & AI Proxy
    ├── src/
    │   ├── controllers/             # Handler rute film, serial, stream, config, dan AI
    │   ├── routes/                  # Definisi seluruh endpoint REST API
    │   └── scrapers/                # Parser metadata film, serial, genre, negara, tahun
    ├── scripts/                     # Post-build path alias rewriter untuk deployment
    └── vercel.json                  # Konfigurasi build & output deployment Vercel
```

---

## Cara Menjalankan Proyek

### 1. Menjalankan Backend API (`lk21-api`)
```powershell
cd lk21-api
npm install
npm run build
npm start
```
Siapkan file `.env` di dalam `lk21-api/` berisi: `PORT=8080`, `LK21_URL`, `ND_URL`, `LK21_REFERER`, `GROQ_API_KEY`, dan `GROQ_MODEL`.

### 2. Menjalankan Aplikasi Flutter (`cineva-flutter`)
Pastikan kedua file SQL pada `cineva-flutter/supabase/migrations/` sudah dijalankan di **Supabase SQL Editor**, serta file `cineva-flutter/.env` telah diisi (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `GROQ_API_KEY`, `GROQ_MODEL`).

```powershell
cd cineva-flutter
flutter pub get
flutter run --dart-define-from-file=.env --dart-define=API_URL=http://10.0.2.2:8080
```

### 3. Build Versi Release APK
```powershell
cd cineva-flutter
flutter build apk --release --dart-define-from-file=.env --dart-define=API_URL=http://10.0.2.2:8080
```
*(Ganti `API_URL` dengan IP LAN laptop atau domain server/tunnel apabila dijalankan di perangkat Android fisik.)*

---

## Rilis Aplikasi (Android APK Release)

Versi release APK dapat diunduh melalui halaman **GitHub Releases** repository ini:
- [Unduh Release APK di GitHub Releases](https://github.com/affanjr07/Cineva/releases)

---

## Kendala & Keputusan Teknis

1. **Deployment Serverless & Proteksi Anti-Bot Upstream:** Saat backend `lk21-api` dideploy ke Vercel (`https://cineva-api.vercel.app`), endpoint konfigurasi (`/config`) dan proxy AI (`/ai/chat`) berjalan normal (`200 OK`), namun situs sumber katalog film memberlakukan verifikasi anti-bot Cloudflare (`403`) terhadap IP datacenter cloud. Sebagai keputusan teknis, demo penuh dijalankan dengan server backend melalui koneksi lokal/non-terblokir (atau VPS/tunnel) agar katalog film dan streaming tetap berjalan optimal.
2. **Stabilitas Dialog Edit Profil:** Pengelolaan `TextEditingController` pada dialog pembaruan nama dipindahkan ke `StatefulWidget` khusus sehingga tidak memicu error `_dependents.isEmpty` ketika dialog ditutup saat animasi berlangsung.
