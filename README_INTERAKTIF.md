# UKu — hasil penggabungan interaktif

Basis project yang dipakai adalah `UAS-KEL3-MOBILE`. Asset gambar dan ikon dari project tersebut dipertahankan.

## Perubahan
- Tampilan dan asset yang sudah ada dipertahankan.
- Form Pengeluaran sekarang interaktif: kategori, jumlah, tanggal, lokasi, keperluan, metode pembayaran, validasi, dan simpan data.
- Data pengeluaran langsung memperbarui Beranda, Budget, dan Transaksi.
- Rekap Aktivitas memakai grafik nyata `fl_chart` (bar chart dan pie chart), bukan gambar statis.
- Tanggal pada Rekap dan Transaksi dapat dipilih.
- Budget dapat diubah.
- Target Nabung dapat dibuat dan saldo target dapat ditambah.
- Login, daftar, profil, pengeluaran, budget, dan tabungan memakai mobile API ketika pengguna masuk.
- Splash tampil 10 detik lalu menuju login; lupa password mengirim OTP email melalui backend.
- Mode Foto Bill menampilkan preview kamera langsung dan dapat mengambil gambar struk.
- File yang sudah ada dengan nama/path yang sama di project UAS tidak digandakan; file baru hanya ditambahkan bila belum ada.

## Menjalankan

1. Jalankan backend dari folder `backend` (bukan `backend/mobile`):

   ```bash
   cd backend
   npm install
   npm run dev
   ```

   Backend berjalan di port `5001` (`http://localhost:5001`).

2. Pastikan HP Android terhubung via USB dengan **USB debugging** aktif, lalu cek dengan:

   ```bash
   adb devices
   ```

   HP harus muncul dengan status `device` (bukan `unauthorized`/`offline`). Jika baru pertama kali, setujui prompt **Allow USB debugging** di layar HP.

3. Jalankan Flutter dari folder `FE`:

   ```bash
   cd FE
   flutter pub get
   flutter run --dart-define=API_BASE_URL=http://IP_KOMPUTER:5001/api
   ```

   - Android Emulator: `http://10.0.2.2:5001/api`
   - HP fisik: ganti `IP_KOMPUTER` dengan IP LAN komputer (misal `http://192.168.1.10:5001/api`). HP dan komputer harus berada di jaringan Wi-Fi yang sama, dan firewall Windows harus mengizinkan port `5001`.
   - Windows desktop: `http://localhost:5001/api`

Tanpa `--dart-define`, aplikasi memakai `10.0.2.2` di Android, yang hanya benar untuk emulator—bukan HP fisik.
