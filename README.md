# CitruLens 🍊

Aplikasi mobile **Flutter (Android)** untuk **deteksi penyakit kulit jeruk secara 100% offline** melalui **scan kamera HP** atau **upload foto dari galeri**, ditenagai model AI **MobileNetV2 (LiteRT / TensorFlow Lite FP16)** yang tertanam langsung di dalam aplikasi.

## Unduh & Pasang APK (Android)

1. Buka halaman **Releases**: [CitruLens Releases](https://github.com/Yeoxin-dev/CitruLens/releases/latest)
2. Unduh file **`CitruLens-v1.3.0.apk`** pada bagian **Assets** (untuk Android 7.0 / API 24 ke atas).
3. Buka file APK di HP Android Anda. Jika diminta, izinkan **Instal aplikasi tidak dikenal (Install unknown apps)** pada browser/file manager.
4. Selesai! Aplikasi dapat langsung dipakai dalam **mode pesawat (offline)** tanpa koneksi internet.

## Pipeline AI 2-Tahap Offline (v3)

1. **Tahap 1 — Citrus Gatekeeper v3 (`assets/models/citrus_gatekeeper.tflite`, `2,91 MB`):** Model biner `MobileNetV2 (α=0.75)` terlatih khusus (`citrus` vs `not_citrus`) menggunakan seluruh 5 kelas jeruk (termasuk busuk & CVPD) vs `998` objek nyata ImageNet + apel/pisang + permukaan polos.
2. **Tahap 2 — Deteksi Penyakit v3 (`assets/models/citrulens_model.tflite`, `4,72 MB`):** Model `MobileNetV2 (α=1.0)` terlatih dengan **deduplikasi perseptual `dhash`** dan **latar belakang foto nyata** untuk mengklasifikasi 5 kondisi kulit jeruk (`black_spot`, `canker`, `greening`, `healthy`, `rotten_mold`).

## Evaluasi Model v3 (Jujur & Bebas Kebocoran Duplikat)

- **Gatekeeper v3 (`570` uji):** **`99,3%`** (`citrus` recall **`99,2%`**, `not_citrus` recall **`99,5%`**, apel+pisang **`16/16`** ditolak, permukaan polos **`6/6`** ditolak).
- **Disease v3 (`488` uji `dhash`-dedup):** **`97,1%`** (`macro F1 = 97,7%`).
- **Foto kebun asli (Rauf et al., tanpa *crop*):** **`51/57` (`89,5%`)** — naik dari `v2` (`38/57` = `66,7%`).
- **Jeruk segar asli (`fresh_oranges_raw`):** **`25/25` (`100%`)**, **salah tebak CVPD:** **`0/50`**.
- **Jeruk busuk asli (`rotten_oranges_raw`):** **`23/25` (`92,0%`)**.

![CitruLens Confusion Matrix](ml/confusion_matrix.png)

## Fitur Utama

- **100% Offline Tanpa Internet** — Model AI (`assets/models/citrulens_model.tflite`), label, font (`Plus Jakarta Sans`), gambar sampel, dan kamus penyakit semuanya dibundel lokal di perangkat. `AndroidManifest.xml` tidak meminta izin `INTERNET`.
- **Pindai Kamera HP & Upload Galeri** — Tampilan kamera langsung dengan *reticle* pemindaian kulit jeruk, tombol *flash/torch*, serta pilihan unggah foto dari galeri.
- **Uji Cepat Sampel Offline** — 5 sampel citra kulit jeruk dari set uji tersedia langsung di beranda untuk mencoba inferensi AI offline dalam 1 ketukan.
- **Diagnosis & Rekomendasi Terstruktur** — Nama penyakit (Bahasa Indonesia & ilmiah), tingkat keparahan, ringkasan keamanan konsumsi, grafik distribusi probabilitas seluruh kelas, gejala, penyebab, penanganan organik & kimia, pencegahan, serta waktu inferensi (`ms`).
- **Riwayat Pindai Lokal** — Disimpan offline di perangkat menggunakan `SharedPreferences` + penyimpanan salinan foto di direktori dokumen aplikasi, lengkap dengan statistik, filter per kelas, catatan kebun, dan hapus geser (*swipe-to-delete*).
- **Kamus Penyakit Jeruk Offline** — Referensi lengkap dan dapat dicari untuk seluruh kelas yang dikenali model.
- **Transparansi Model AI** — Halaman spesifikasi menampilkan arsitektur, ukuran file `.tflite`, resolusi input, jumlah dataset, akurasi uji TFLite, dan F1-score per kelas.

## 5 Kelas Deteksi Kulit Jeruk

| Label Model | Nama Indonesia | Nama Ilmiah |
| --- | --- | --- |
| `black_spot` | Bintik Hitam (Black Spot) | *Phyllosticta citricarpa* |
| `canker` | Kanker Jeruk (Citrus Canker) | *Xanthomonas citri subsp. citri* |
| `greening` | CVPD / Greening (HLB) | *Candidatus Liberibacter asiaticus* |
| `healthy` | Jeruk Sehat & Segar | *Citrus spp.* |
| `rotten_mold` | Busuk & Jamur Kulit | *Penicillium digitatum / P. italicum* |

## Arsitektur AI & Offline Runtime

- **Model**: `MobileNetV2 (alpha=1.0)`, *transfer learning* + *fine-tuning* 35 layer teratas.
- **Format**: TensorFlow Lite / LiteRT (kuantisasi **FP16**), input RGB `224 × 224 × 3` `float32 [0..255]` (normalisasi `[-1, 1]` berada di dalam graf model via layer `Rescaling`).
- **Runtime Mobile**: [`flutter_litert`](https://pub.dev/packages/flutter_litert) (`^4.5.0`) — penerus resmi `tflite_flutter` dengan runtime native terbundel untuk Android (`minSdk 24`).
- **Pra-pemrosesan**: Dijalankan di *background isolate* (`compute`) menggunakan `package:image` (koreksi orientasi EXIF, *center-crop* persegi, *resize* bilinear `224 × 224`).

## Struktur Proyek

```text
citrulens/
├── android/app/src/main/AndroidManifest.xml   # Izin kamera & galeri (tanpa INTERNET)
├── assets/
│   ├── models/
│   │   ├── citrulens_model.tflite             # Model AI MobileNetV2 FP16 offline
│   │   ├── labels.txt                         # Urutan label kelas
│   │   └── model_metadata.json                # Metrik akurasi & spesifikasi model
│   ├── data/diseases_id.json                  # Kamus penyakit Bahasa Indonesia offline
│   ├── fonts/PlusJakartaSans-*.ttf            # Tipografi lokal offline
│   ├── images/citrulens_logo.png              # Logo aplikasi CitruLens
│   └── samples/sample_*.jpg                   # 5 sampel uji cepat offline
├── lib/
│   ├── models/                                # DiseaseInfo, ScanResult, ModelInfo
│   ├── services/                              # LiteRtClassifierService, HistoryStorageService
│   ├── screens/                               # Home, Scanner, Result, History, Kamus, ModelInfo
│   ├── theme/app_theme.dart                   # Material 3 citrus-botanical theme
│   └── widgets/common_widgets.dart            # ScanImage & SeverityBadge
└── test/widget_test.dart                      # Pengujian widget offline
```

## Menjalankan & Build APK

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

File APK hasil build tersedia di `build/app/outputs/flutter-apk/app-release.apk` dan dapat langsung dipasang di perangkat Android (API 24 / Android 7.0 ke atas) serta dipakai penuh dalam mode pesawat (*airplane mode*).
