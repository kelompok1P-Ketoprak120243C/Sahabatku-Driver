import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'driver_home_view.dart';
import 'welcome_driver_view.dart';

class DriverRatingView extends StatefulWidget {
  final String orderId;
  final String namaCustomer;

  const DriverRatingView({
    super.key,
    required this.orderId,
    required this.namaCustomer,
  });

  @override
  State<DriverRatingView> createState() => _DriverRatingViewState();
}

class _DriverRatingViewState extends State<DriverRatingView> {
  // Palet Clean Light UI Sahabatku Delivery
  final Color brandBlue = const Color(0xFF0085FF);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberGold = Color(0xFFF59E0B);

  int _rating = 5;
  final TextEditingController _ulasanController = TextEditingController();
  final Set<String> _selectedQuickTags = {};
  bool _isLoading = false;
  Future<DocumentSnapshot>? _orderFuture;

  final List<String> _quickTags = [
    'Ramah & Sopan',
    'Titik Jemput Akurat',
    'Tepat Waktu',
    'Komunikasi Jelas',
    'Sabar Menunggu',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.orderId.isNotEmpty) {
      _orderFuture = FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .get();
    }
  }

  @override
  void dispose() {
    _ulasanController.dispose();
    super.dispose();
  }

  String _formatRupiah(num nominal) {
    final String str = nominal.toInt().toString();
    final RegExp reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return 'Rp ${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')}';
  }

  String _labelRating(int stars) {
    switch (stars) {
      case 5:
        return '5.0 • Penumpang Sangat Baik';
      case 4:
        return '4.0 • Penumpang Menyenangkan';
      case 3:
        return '3.0 • Cukup Baik';
      case 2:
        return '2.0 • Kurang Memuaskan';
      default:
        return '1.0 • Ada Kendala';
    }
  }

  void _toggleQuickTag(String tag) {
    setState(() {
      if (_selectedQuickTags.contains(tag)) {
        _selectedQuickTags.remove(tag);
      } else {
        _selectedQuickTags.add(tag);
      }
    });
  }

  Future<void> _kirimUlasan() async {
    if (widget.orderId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Error: ID Orderan Tidak Valid!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. TARIK DATA ORDERAN
      var orderDoc = await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .get();
      if (!orderDoc.exists) throw Exception("Data orderan tidak ditemukan");

      var dataOrder = orderDoc.data()!;
      int hargaTotal = (dataOrder['harga'] as num?)?.toInt() ?? 0;
      String currentDriverId = (dataOrder['id_driver'] ?? '').toString();
      String metodePembayaran =
          (dataOrder['metode_pembayaran'] ?? 'Tunai').toString();

      String customerId =
          (dataOrder['customer_id'] ?? dataOrder['id_customer'] ?? '')
              .toString();

      // 2. TARIK PERSENTASE KOMISI DARI ADMIN PANEL
      int komisiPersen = 10;
      try {
        var rateDoc = await FirebaseFirestore.instance
            .collection('system_settings')
            .doc('rates')
            .get();
        if (rateDoc.exists) {
          komisiPersen =
              (rateDoc.data()?['komisi_persen'] as num?)?.toInt() ??
                  (rateDoc.data()?['persentase_komisi'] as num?)?.toInt() ??
                  10;
        }
      } catch (e) {
        debugPrint("Gagal tarik komisi admin, pakai default 10%");
      }

      // 3. RUMUS POTONGAN & PENDAPATAN BERSIH DRIVER
      int potonganAdmin = (hargaTotal * (komisiPersen / 100)).round();
      int pendapatanBersihDriver = hargaTotal - potonganAdmin;

      // 4. UPDATE SALDO DOMPET DRIVER (PISAHKAN TUNAI VS SAHABATPAY)
      if (currentDriverId.isNotEmpty) {
        if (metodePembayaran.toLowerCase() == 'tunai') {
          // Order Tunai: Uang 100% sudah di tangan driver, dompet digital HANYA dipotong komisi 10%
          await FirebaseFirestore.instance
              .collection('active_drivers')
              .doc(currentDriverId)
              .set({
            'saldo': FieldValue.increment(-potonganAdmin),
            'total_tarikan': FieldValue.increment(1),
          }, SetOptions(merge: true));
        } else {
          // Order SahabatPay: Masukkan pendapatan bersih 90% ke dompet digital driver
          await FirebaseFirestore.instance
              .collection('active_drivers')
              .doc(currentDriverId)
              .set({
            'saldo': FieldValue.increment(pendapatanBersihDriver),
            'total_tarikan': FieldValue.increment(1),
          }, SetOptions(merge: true));
        }
      }

      // 5. UPDATE RATING CUSTOMER (SINKRON UNTUK SEMUA HALAMAN DRIVER)
      if (customerId.isNotEmpty) {
        var db = FirebaseFirestore.instance;
        var customerRef = db.collection('customers').doc(customerId);

        await db.runTransaction((transaction) async {
          var snapshot = await transaction.get(customerRef);
          if (snapshot.exists) {
            var dataCust = snapshot.data()!;

            double ratingLama = double.tryParse(
                  dataCust['rating_customer']?.toString() ??
                      dataCust['rating']?.toString() ??
                      '5.0',
                ) ??
                5.0;
            int jumlahReviewLama = (dataCust['jumlah_rating'] ??
                    dataCust['total_rating'] ??
                    dataCust['jumlah_ulasan'] ??
                    0 as num)
                .toInt();

            int jumlahReviewBaru = jumlahReviewLama + 1;
            double ratingBaru =
                ((ratingLama * jumlahReviewLama) + _rating) / jumlahReviewBaru;

            int totalBintangLama =
                (dataCust['total_bintang'] as num?)?.toInt() ??
                    (ratingLama * jumlahReviewLama).round();
            int totalBintangBaru = totalBintangLama + _rating;

            // Simpan ke kedua format field agar terbaca di PickupPassengerView & DriverHomeView
            transaction.set(
              customerRef,
              {
                'rating_customer': double.parse(ratingBaru.toStringAsFixed(1)),
                'jumlah_rating': jumlahReviewBaru,
                'total_bintang': totalBintangBaru,
                'jumlah_ulasan': jumlahReviewBaru,
              },
              SetOptions(merge: true),
            );
          }
        });
      }

      // Gabungkan tag cepat + catatan manual
      final List<String> gabunganUlasan = [
        ..._selectedQuickTags,
        if (_ulasanController.text.trim().isNotEmpty)
          _ulasanController.text.trim(),
      ];
      final String ulasanFinal =
          gabunganUlasan.isEmpty ? '-' : gabunganUlasan.join(', ');

      // 6. SIMPAN ULASAN & TUTUP ORDERAN
      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .update({
        'status': 'selesai',
        'waktu_selesai': FieldValue.serverTimestamp(),
        'rating_buat_customer': _rating,
        'ulasan_buat_customer': ulasanFinal,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Transaksi selesai! Pendapatan telah dicatat.'),
          backgroundColor: _emeraldGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

      // 7. KEMBALI KE BERANDA PETA
      if (currentDriverId.isEmpty) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const DriverLoginView()),
          (route) => false,
        );
      } else {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(
            builder: (context) => DriverHomeView(driverId: currentDriverId),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyelesaikan pesanan: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSlate,
      appBar: AppBar(
        title: const Text(
          'Ringkasan & Penilaian',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17,
            letterSpacing: -0.3,
          ),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _borderLight),
        ),
      ),
      body: FutureBuilder<DocumentSnapshot>(
        future: _orderFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _DriverRatingSkeleton();
          }

          String customerId = '';
          int hargaTotal = 0;
          String metodeBayar = 'SahabatPay';
          int komisiPct = 10;

          if (snapshot.hasData && snapshot.data!.exists) {
            var orderData = snapshot.data!.data() as Map<String, dynamic>;
            customerId =
                (orderData['customer_id'] ?? orderData['id_customer'] ?? '')
                    .toString();
            hargaTotal = (orderData['harga'] as num?)?.toInt() ?? 0;
            metodeBayar =
                (orderData['metode_pembayaran'] ?? 'SahabatPay').toString();
            komisiPct =
                (orderData['persentase_komisi'] as num?)?.toInt() ?? 10;
          }

          final int potongan = (hargaTotal * (komisiPct / 100)).round();
          final int bersih = hargaTotal - potongan;
          final bool isTunai = metodeBayar.toLowerCase().contains('tunai');

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. KARTU RINGKASAN PENDAPATAN DRIVER (ALA GOJEK/GRAB DRIVER)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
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
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: _softGreenBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.check_circle_rounded,
                                  color: _emeraldGreen,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Pengantaran Selesai',
                                style: TextStyle(
                                  color: _textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isTunai
                                  ? const Color(0xFFFEF3C7)
                                  : _softBlueBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isTunai ? 'TUNAI' : 'SAHABATPAY',
                              style: TextStyle(
                                color: isTunai
                                    ? const Color(0xFF92400E)
                                    : brandBlue,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Divider(height: 1, color: _borderLight),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Tarif Perjalanan',
                            style: TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            _formatRupiah(hargaTotal),
                            style: const TextStyle(
                              color: _textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Potongan Aplikasi ($komisiPct%)',
                            style: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          Text(
                            '- ${_formatRupiah(potongan)}',
                            style: const TextStyle(
                              color: Color(0xFFE11D48),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: _borderLight),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Pendapatan Bersih Anda',
                            style: TextStyle(
                              color: _textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            _formatRupiah(bersih),
                            style: const TextStyle(
                              color: _emeraldGreen,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 2. KARTU PENILAIAN PENUMPANG
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _borderLight),
                  ),
                  child: Column(
                    children: [
                      StreamBuilder<DocumentSnapshot>(
                        stream: customerId.isNotEmpty
                            ? FirebaseFirestore.instance
                                .collection('customers')
                                .doc(customerId)
                                .snapshots()
                            : null,
                        builder: (context, custSnapshot) {
                          String profileUrl = '';
                          double currentRating = 5.0;
                          int totalReview = 0;

                          if (custSnapshot.hasData &&
                              custSnapshot.data!.exists) {
                            var custData = custSnapshot.data!.data()
                                as Map<String, dynamic>;
                            profileUrl = (custData['profile_image'] ??
                                    custData['foto_profil'] ??
                                    custData['foto'] ??
                                    '')
                                .toString();
                            currentRating = double.tryParse(
                                  custData['rating_customer']?.toString() ??
                                      '5.0',
                                ) ??
                                5.0;
                            totalReview = (custData['jumlah_rating'] ??
                                    custData['jumlah_ulasan'] ??
                                    0 as num)
                                .toInt();
                          }

                          return Column(
                            children: [
                              Container(
                                height: 72,
                                width: 72,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _softBlueBg,
                                  border: Border.all(
                                    color: const Color(0xFFBAE6FD),
                                    width: 2,
                                  ),
                                  image: profileUrl.isNotEmpty
                                      ? DecorationImage(
                                          image: NetworkImage(profileUrl),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: profileUrl.isEmpty
                                    ? Icon(
                                        Icons.person_rounded,
                                        size: 36,
                                        color: brandBlue,
                                      )
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Beri penilaian untuk penumpang',
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.namaCustomer,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18.5,
                                  fontWeight: FontWeight.w800,
                                  color: _textPrimary,
                                ),
                              ),
                              if (totalReview > 0) ...[
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: _amberGold,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Rating saat ini: ${currentRating.toStringAsFixed(1)} ($totalReview ulasan)',
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 18),

                      // Deretan Bintang Interaktif
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(5, (index) {
                          bool isSelected = index < _rating;
                          return GestureDetector(
                            onTap: () => setState(() => _rating = index + 1),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              child: Icon(
                                isSelected
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: isSelected
                                    ? _amberGold
                                    : const Color(0xFFCBD5E1),
                                size: 40,
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _softBlueBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _labelRating(_rating),
                          style: TextStyle(
                            fontSize: 12,
                            color: brandBlue,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Chip Komentar Cepat
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: _quickTags.map((tag) {
                          final bool active = _selectedQuickTags.contains(tag);
                          return InkWell(
                            onTap: () => _toggleQuickTag(tag),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: active ? _softBlueBg : _bgSlate,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: active ? brandBlue : _borderLight,
                                ),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  color: active ? brandBlue : _textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3. CATATAN TAMBAHAN (OPSIONAL)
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
                      const Text(
                        'Catatan Tambahan (Opsional)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _ulasanController,
                        maxLines: 3,
                        maxLength: 150,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: _textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'Tulis kesan Anda terhadap penumpang ini...',
                          hintStyle: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 13,
                          ),
                          fillColor: _bgSlate,
                          filled: true,
                          contentPadding: const EdgeInsets.all(14),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: _borderLight),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                BorderSide(color: brandBlue, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // 4. TOMBOL KIRIM & SELESAI
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brandBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _isLoading ? null : _kirimUlasan,
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Text(
                            'Kirim Penilaian & Selesai',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ============================================================================
// SKELETON LOADING SHIMMER TANPA PACKAGE EKSTERNAL (AMAN DI SEMUA PROJECT)
// ============================================================================
class _DriverRatingSkeleton extends StatefulWidget {
  const _DriverRatingSkeleton();

  @override
  State<_DriverRatingSkeleton> createState() => _DriverRatingSkeletonState();
}

class _DriverRatingSkeletonState extends State<_DriverRatingSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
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
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              _box(height: 20, width: double.infinity),
              const SizedBox(height: 14),
              _box(height: 14, width: double.infinity),
              const SizedBox(height: 8),
              _box(height: 14, width: double.infinity),
              const SizedBox(height: 14),
              _box(height: 22, width: double.infinity),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              _box(height: 72, width: 72, radius: 36),
              const SizedBox(height: 14),
              _box(height: 14, width: 160),
              const SizedBox(height: 8),
              _box(height: 20, width: 200),
              const SizedBox(height: 20),
              _box(height: 38, width: 240, radius: 20),
            ],
          ),
        ),
      ],
    );
  }
}