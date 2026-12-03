import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

import 'driver_tarik_saldo_view.dart';
import 'welcome_driver_view.dart';

class DriverProfilView extends StatefulWidget {
  final String driverId;

  const DriverProfilView({super.key, required this.driverId});

  @override
  State<DriverProfilView> createState() => _DriverProfilViewState();
}

class _DriverProfilViewState extends State<DriverProfilView> {
  static const Color _brandBlue = Color(0xFF0085FF);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberGold = Color(0xFFF59E0B);
  static const Color _roseRed = Color(0xFFE11D48);

  String _formatRupiah(num number) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  String _formatTanggal(Timestamp? ts) {
    if (ts == null) return 'Baru saja';
    return DateFormat('dd MMM yyyy • HH:mm').format(ts.toDate());
  }

  void _bukaModalEditRekening(Map<String, dynamic> driverData) {
    final bankCtrl = TextEditingController(
      text: (driverData['nama_bank'] ?? driverData['bank_pencairan'] ?? 'JAGO')
          .toString(),
    );
    final noRekCtrl = TextEditingController(
      text: (driverData['no_rekening'] ??
              driverData['rekening_pencairan'] ??
              '')
          .toString(),
    );
    final namaRekCtrl = TextEditingController(
      text: (driverData['nama_rekening'] ??
              driverData['name'] ??
              driverData['nama'] ??
              '')
          .toString(),
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ubah Rekening Pencairan Utama',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: bankCtrl,
                decoration: InputDecoration(
                  labelText: 'Nama Bank / E-Wallet (Cth: JAGO, BRI, BCA, DANA)',
                  filled: true,
                  fillColor: _bgSlate,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _borderLight),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noRekCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Nomor Rekening / Nomor E-Wallet',
                  filled: true,
                  fillColor: _bgSlate,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _borderLight),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: namaRekCtrl,
                decoration: InputDecoration(
                  labelText: 'Atas Nama Pemilik Rekening',
                  filled: true,
                  fillColor: _bgSlate,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _borderLight),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _brandBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () async {
                    await FirebaseFirestore.instance
                        .collection('active_drivers')
                        .doc(widget.driverId)
                        .set({
                      'nama_bank': bankCtrl.text.trim().toUpperCase(),
                      'bank_pencairan': bankCtrl.text.trim().toUpperCase(),
                      'no_rekening': noRekCtrl.text.trim(),
                      'nama_rekening': namaRekCtrl.text.trim(),
                    }, SetOptions(merge: true));
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text(
                    'Simpan Rekening',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _konfirmasiKeluar() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Keluar dari Akun Mitra?',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
            color: _textPrimary,
          ),
        ),
        content: const Text(
          'Pastikan status Anda sudah Offline sebelum keluar dari aplikasi.',
          style: TextStyle(fontSize: 13, color: _textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Batal',
              style: TextStyle(
                color: _textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _roseRed,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await FirebaseFirestore.instance
                  .collection('active_drivers')
                  .doc(widget.driverId)
                  .set({'is_online': false}, SetOptions(merge: true));
              await FirebaseAuth.instance.signOut();
              if (mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const DriverLoginView(),
                  ),
                  (route) => false,
                );
              }
            },
            child: const Text(
              'Ya, Keluar',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSlate,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Profil & Penilaian Mitra',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17.5,
            letterSpacing: -0.3,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _borderLight),
        ),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('active_drivers')
            .doc(widget.driverId)
            .snapshots(),
        builder: (context, driverSnap) {
          if (driverSnap.connectionState == ConnectionState.waiting) {
            return const _DriverProfileSkeleton();
          }

          final Map<String, dynamic> d =
              (driverSnap.data?.data() as Map<String, dynamic>?) ?? {};
          final String nama =
              (d['name'] ?? d['nama'] ?? 'Mitra Sahabatku').toString();
          final String plat =
              (d['plat'] ?? d['plat_nomor'] ?? 'E - - -').toString();
          final String motor =
              (d['motor'] ?? d['kendaraan'] ?? 'Motor Operasional').toString();
          final String fotoUrl =
              (d['foto_driver'] ?? d['profile_image'] ?? d['foto'] ?? '')
                  .toString();
          final String phone = (d['phone'] ?? d['no_hp'] ?? '-').toString();

          final int totalBintangProfil =
              (d['total_bintang'] as num?)?.toInt() ?? 0;
          final int jumlahUlasanProfil =
              (d['jumlah_ulasan'] as num?)?.toInt() ?? 0;
          final double avgProfil = jumlahUlasanProfil > 0
              ? (totalBintangProfil / jumlahUlasanProfil)
              : 5.0;

          // Membaca nama_bank, no_rekening, nama_rekening sesuai struktur pendaftaran
          final String bankPencairan =
              (d['nama_bank'] ?? d['bank_pencairan'] ?? 'Belum diatur')
                  .toString();
          final String noRekening =
              (d['no_rekening'] ?? d['rekening_pencairan'] ?? '-').toString();
          final String namaRekening = (d['nama_rekening'] ?? nama).toString();

          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('orders')
                .where('id_driver', isEqualTo: widget.driverId)
                .snapshots(),
            builder: (context, ordersSnap) {
              final allOrders = ordersSnap.data?.docs ?? [];

              int selesaiCount = 0;
              int batalCount = 0;
              int totalTipTerkumpul = 0;
              final Map<int, int> starCounts = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
              final List customerReviews = [];

              for (var doc in allOrders) {
                final Map<String, dynamic> o =
                    doc.data() as Map<String, dynamic>;
                final String st =
                    (o['status'] ?? '').toString().toLowerCase();
                if (st == 'selesai') {
                  selesaiCount++;
                } else if (st == 'dibatalkan') {
                  batalCount++;
                }

                final int tip = (o['tip_driver'] as num?)?.toInt() ?? 0;
                totalTipTerkumpul += tip;

                final int? rDriver =
                    (o['rating_buat_driver'] as num?)?.toInt();
                if (rDriver != null && rDriver >= 1 && rDriver <= 5) {
                  starCounts[rDriver] = (starCounts[rDriver] ?? 0) + 1;
                  customerReviews.add({
                    'id': doc.id,
                    'nama_customer':
                        (o['nama_customer'] ?? 'Pelanggan').toString(),
                    'rating': rDriver,
                    'ulasan': (o['ulasan_buat_driver'] ?? '-').toString(),
                    'tip': tip,
                    'layanan': (o['layanan'] ?? 'Sahabat Ride').toString(),
                    'waktu':
                        (o['waktu_selesai'] ?? o['waktu_pesan']) as Timestamp?,
                  });
                }
              }

              customerReviews.sort((a, b) {
                final Timestamp tA =
                    (a['waktu'] as Timestamp?) ?? Timestamp.now();
                final Timestamp tB =
                    (b['waktu'] as Timestamp?) ?? Timestamp.now();
                return tB.compareTo(tA);
              });

              final int totalOrderDiterima = selesaiCount + batalCount;
              final int completionRate = totalOrderDiterima > 0
                  ? ((selesaiCount / totalOrderDiterima) * 100).round()
                  : 100;

              final int totalRatedOrders = customerReviews.length;

              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. KARTU IDENTITAS MITRA DRIVER
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _softBlueBg,
                                  border: Border.all(
                                    color: _softBlueBorder,
                                    width: 2,
                                  ),
                                  image: fotoUrl.isNotEmpty
                                      ? DecorationImage(
                                          image: NetworkImage(fotoUrl),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: fotoUrl.isEmpty
                                    ? const Icon(
                                        Icons.person_rounded,
                                        color: _brandBlue,
                                        size: 32,
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            nama,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: _textPrimary,
                                              fontSize: 16.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.verified_rounded,
                                          color: _brandBlue,
                                          size: 17,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '$motor • $phone',
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _bgSlate,
                                        borderRadius: BorderRadius.circular(8),
                                        border:
                                            Border.all(color: _borderLight),
                                      ),
                                      child: Text(
                                        plat,
                                        style: const TextStyle(
                                          color: _textPrimary,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 12,
                                          letterSpacing: 0.8,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 14),
                            child: Divider(height: 1, color: _borderLight),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: _buildMetricItem(
                                  icon: Icons.star_rounded,
                                  iconColor: _amberGold,
                                  value: avgProfil.toStringAsFixed(1),
                                  label: '$jumlahUlasanProfil Ulasan',
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 34,
                                color: _borderLight,
                              ),
                              Expanded(
                                child: _buildMetricItem(
                                  icon: Icons.two_wheeler_rounded,
                                  iconColor: _brandBlue,
                                  value: '$selesaiCount',
                                  label: 'Order Selesai',
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 34,
                                color: _borderLight,
                              ),
                              Expanded(
                                child: _buildMetricItem(
                                  icon: Icons.verified_user_outlined,
                                  iconColor: _emeraldGreen,
                                  value: '$completionRate%',
                                  label: 'Penyelesaian',
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 34,
                                color: _borderLight,
                              ),
                              Expanded(
                                child: _buildMetricItem(
                                  icon: Icons.volunteer_activism_outlined,
                                  iconColor: _emeraldGreen,
                                  value: _formatRupiah(totalTipTerkumpul),
                                  label: 'Total Tip',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. KARTU REKENING PENCAIRAN TERDAFTAR
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.account_balance_outlined,
                                    color: _brandBlue,
                                    size: 19,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Rekening Pencairan Terdaftar',
                                    style: TextStyle(
                                      color: _textPrimary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              InkWell(
                                onTap: () => _bukaModalEditRekening(d),
                                child: const Text(
                                  'Ubah',
                                  style: TextStyle(
                                    color: _brandBlue,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _bgSlate,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _borderLight),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Bank $bankPencairan • $noRekening',
                                        style: const TextStyle(
                                          color: _textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'a.n. $namaRekening',
                                        style: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _brandBlue,
                                    side: const BorderSide(
                                      color: _softBlueBorder,
                                    ),
                                    backgroundColor: _softBlueBg,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            DriverTarikSaldoView(
                                          driverId: widget.driverId,
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Text(
                                    'Tarik Saldo',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. GRAFIK DISTRIBUSI RATING BINTANG (5★ s/d 1★)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Rincian Penilaian Pelanggan',
                            style: TextStyle(
                              color: _textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Column(
                                children: [
                                  Text(
                                    avgProfil.toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: _textPrimary,
                                    ),
                                  ),
                                  const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.star_rounded,
                                          color: _amberGold, size: 15),
                                      Icon(Icons.star_rounded,
                                          color: _amberGold, size: 15),
                                      Icon(Icons.star_rounded,
                                          color: _amberGold, size: 15),
                                      Icon(Icons.star_rounded,
                                          color: _amberGold, size: 15),
                                      Icon(Icons.star_rounded,
                                          color: _amberGold, size: 15),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '$jumlahUlasanProfil Penilaian',
                                    style: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  children: [5, 4, 3, 2, 1].map((star) {
                                    final int count = starCounts[star] ?? 0;
                                    final double pct = totalRatedOrders > 0
                                        ? (count / totalRatedOrders)
                                        : (star == 5 ? 1.0 : 0.0);
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2.5,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            '$star',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: _textSecondary,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          const Icon(
                                            Icons.star_rounded,
                                            size: 13,
                                            color: _amberGold,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: LinearProgressIndicator(
                                                value: pct,
                                                minHeight: 7,
                                                backgroundColor: _bgSlate,
                                                color: _brandBlue,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          SizedBox(
                                            width: 22,
                                            child: Text(
                                              '$count',
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: _textSecondary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 4. DAFTAR KOMENTAR & ULASAN DARI CUSTOMER
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 10),
                      child: Text(
                        'Ulasan & Masukan Pelanggan',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (customerReviews.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _borderLight),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.reviews_outlined,
                              size: 40,
                              color: Color(0xFF94A3B8),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Belum ada ulasan tertulis dari pelanggan.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...customerReviews.map((rev) {
                        final int stars = (rev['rating'] as int?) ?? 5;
                        final String comment =
                            (rev['ulasan'] ?? '-').toString();
                        final int tip = (rev['tip'] as int?) ?? 0;
                        final String custName =
                            (rev['nama_customer'] ?? 'Pelanggan').toString();
                        final String layanan =
                            (rev['layanan'] ?? 'Sahabat Ride').toString();
                        final Timestamp? waktu = rev['waktu'] as Timestamp?;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _borderLight),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 16,
                                          backgroundColor: _softBlueBg,
                                          child: Text(
                                            custName.isNotEmpty
                                                ? custName[0].toUpperCase()
                                                : 'P',
                                            style: const TextStyle(
                                              color: _brandBlue,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                custName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: _textPrimary,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                ),
                                              ),
                                              Text(
                                                '$layanan • ${_formatTanggal(waktu)}',
                                                style: const TextStyle(
                                                  color: _textSecondary,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.star_rounded,
                                          size: 14,
                                          color: _amberGold,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          '$stars.0',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12,
                                            color: _textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              if (comment.isNotEmpty && comment != '-') ...[
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _bgSlate,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '"$comment"',
                                    style: const TextStyle(
                                      color: _textPrimary,
                                      fontSize: 12.5,
                                      fontStyle: FontStyle.italic,
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ],
                              if (tip > 0) ...[
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _softGreenBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Memberi Tip Apresiasi +${_formatRupiah(tip)}',
                                    style: const TextStyle(
                                      color: _emeraldGreen,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),

                    const SizedBox(height: 16),

                    // 5. TOMBOL KELUAR AKUN
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _roseRed,
                          side: const BorderSide(color: Color(0xFFFECDD3)),
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _konfirmasiKeluar,
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text(
                          'Keluar dari Akun Mitra',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildMetricItem({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: iconColor, size: 15),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _textPrimary,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: _textSecondary,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _DriverProfileSkeleton extends StatefulWidget {
  const _DriverProfileSkeleton();

  @override
  State<_DriverProfileSkeleton> createState() => _DriverProfileSkeletonState();
}

class _DriverProfileSkeletonState extends State<_DriverProfileSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _box({double height = 16, double? width, double radius = 12}) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(_ctrl),
      child: Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _box(height: 155, radius: 18),
        const SizedBox(height: 14),
        _box(height: 110, radius: 18),
        const SizedBox(height: 14),
        _box(height: 150, radius: 18),
        const SizedBox(height: 14),
        _box(height: 100, radius: 16),
      ],
    );
  }
}