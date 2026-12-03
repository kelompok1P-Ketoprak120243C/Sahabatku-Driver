import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import 'pickup_passenger_view.dart';
import 'send_driver_execution_view.dart';

class IncomingOrderView extends StatefulWidget {
  final String driverId;
  final DocumentSnapshot orderDoc;

  const IncomingOrderView({
    super.key,
    required this.driverId,
    required this.orderDoc,
  });

  @override
  State<IncomingOrderView> createState() => _IncomingOrderViewState();
}

class _IncomingOrderViewState extends State<IncomingOrderView> {
  bool _isLoading = false;
  bool _isLoadingProfile = true;

  Timer? _timer;
  int _sisaDetik = 20;
  static const int _totalDetik = 20;

  String _liveFotoCustomer = '';
  String _liveRating = '5.0';
  String _liveJumlahReview = '0';
  int _persentaseKomisi = 10;

  // Palet Clean Light UI Sahabatku Delivery
  static const Color _brandBlue = Color(0xFF0085FF);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _surfaceBg = Color(0xFFF8FAFC);
  static const Color _cardWhite = Color(0xFFFFFFFF);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberWarning = Color(0xFFD97706);
  static const Color _softAmberBg = Color(0xFFFEF3C7);
  static const Color _roseRed = Color(0xFFE11D48);

  @override
  void initState() {
    super.initState();
    _loadRateConfig();
    _tarikDataLiveCustomer();
    _startTimer();
  }

  Future<void> _loadRateConfig() async {
    try {
      var doc = await FirebaseFirestore.instance
          .collection('system_settings')
          .doc('rates')
          .get();
      if (doc.exists && doc.data() != null && mounted) {
        setState(() {
          _persentaseKomisi =
              (doc.data()!['persentase_komisi'] as num?)?.toInt() ??
                  (doc.data()!['komisi_persen'] as num?)?.toInt() ??
                  10;
        });
      }
    } catch (_) {}
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_sisaDetik > 0) {
        setState(() => _sisaDetik--);
      } else {
        _timer?.cancel();
        if (mounted) Navigator.pop(context);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatRupiah(int nominal) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(nominal);
  }

  Future<void> _tarikDataLiveCustomer() async {
    try {
      var dataOrder = widget.orderDoc.data() as Map<String, dynamic>;
      String idCustomer =
          (dataOrder['id_customer'] ?? dataOrder['customer_id'] ?? '')
              .toString();

      if (idCustomer.isNotEmpty) {
        var customerDoc = await FirebaseFirestore.instance
            .collection('customers')
            .doc(idCustomer)
            .get();

        if (customerDoc.exists && mounted) {
          var dataCust = customerDoc.data() as Map<String, dynamic>;
          double? rCust = double.tryParse(
            (dataCust['rating_customer'] ?? dataCust['rating'] ?? '')
                .toString(),
          );
          int jmlReview = (dataCust['jumlah_rating'] ??
                  dataCust['jumlah_ulasan'] ??
                  dataCust['total_rating'] ??
                  0 as num)
              .toInt();

          if (rCust == null && jmlReview > 0) {
            int totalBintang =
                (dataCust['total_bintang'] as num?)?.toInt() ?? 0;
            rCust = totalBintang / jmlReview;
          }

          setState(() {
            _liveFotoCustomer = (dataCust['profile_image'] ??
                    dataCust['foto_profil'] ??
                    dataCust['foto'] ??
                    dataOrder['foto_customer'] ??
                    '')
                .toString();
            _liveRating = (rCust ?? 5.0).toStringAsFixed(1);
            _liveJumlahReview = jmlReview.toString();
            _isLoadingProfile = false;
          });
          return;
        }
      }
    } catch (e) {
      debugPrint("Gagal tarik profil live customer: $e");
    }
    if (mounted) {
      setState(() => _isLoadingProfile = false);
    }
  }

  Future<void> _terimaOrderan() async {
    setState(() => _isLoading = true);
    _timer?.cancel();

    try {
      var db = FirebaseFirestore.instance;
      var orderRef = db.collection('orders').doc(widget.orderDoc.id);
      var driverRef = db.collection('active_drivers').doc(widget.driverId);

      var driverDoc = await driverRef.get();
      var dataDriverAsli = driverDoc.data() ?? {};

      var dataOrder = widget.orderDoc.data() as Map<String, dynamic>;
      String tipeLayanan =
          (dataOrder['tipe_layanan'] ?? '').toString().toLowerCase();
      String namaLayanan =
          (dataOrder['layanan'] ?? '').toString().toLowerCase();
      bool isSendOrder =
          tipeLayanan == 'send' || namaLayanan.contains('send');

      int hargaTotal = int.tryParse(dataOrder['harga']?.toString() ?? '0') ?? 0;
      int komisi = dataOrder['komisi_perusahaan'] != null
          ? (dataOrder['komisi_perusahaan'] as num).toInt()
          : ((hargaTotal * _persentaseKomisi) / 100).round();
      int pendapatanBersih = hargaTotal - komisi;
      String metodeBayar =
          (dataOrder['metode_pembayaran'] ?? 'Tunai').toString();
      bool isTunai = metodeBayar.toLowerCase() == 'tunai';

      bool suksesDapat = await db.runTransaction((transaction) async {
        var snapshot = await transaction.get(orderRef);
        if (!snapshot.exists) throw Exception("Orderan sudah tidak tersedia.");

        String currentStatus = snapshot.get('status').toString().toLowerCase();

        if (currentStatus == 'mencari_driver') {    
          transaction.update(orderRef, {
            
            'status': 'diterima',
            'id_driver': widget.driverId,
            'nama_driver': dataDriverAsli['name'] ??
                dataDriverAsli['nama'] ??
                'Mitra Sahabatku',
            'plat_nomor':
                dataDriverAsli['plat'] ?? dataDriverAsli['plat_nomor'] ?? '-',
            'kendaraan_driver': dataDriverAsli['motor'] ??
                dataDriverAsli['kendaraan'] ??
                '-',
            'foto_driver': dataDriverAsli['foto_wajah'] ??
                dataDriverAsli['foto_driver'] ??
                dataDriverAsli['profile_image'] ??
                '',
            'harga': hargaTotal,
            'komisi_perusahaan': komisi,
            'pendapatan_driver': pendapatanBersih,
            'persentase_komisi': _persentaseKomisi,
            'tagihan_tunai': isTunai ? hargaTotal : 0,
          });
          return true;
        } else {
          return false;
        }
      });

      if (!mounted) return;

      if (suksesDapat) {
        // ARAHKAN SESUAI JENIS LAYANAN: SAHABAT SEND vs SAHABAT RIDE
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => isSendOrder
                ? SendDriverExecutionView(orderId: widget.orderDoc.id)
                : PickupPassengerView(orderId: widget.orderDoc.id),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Orderan sudah diambil mitra lain.'),
            backgroundColor: Colors.orange,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memproses order: $e'),
          backgroundColor: Colors.red,
        ),
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    var data = widget.orderDoc.data() as Map<String, dynamic>;

    String namaCustomer = (data['nama_pengirim'] ??
            data['nama_customer'] ??
            'Pelanggan Sahabatku')
        .toString();
    String metodeBayar =
        (data['metode_pembayaran'] ?? 'Tunai').toString();
    bool isTunai = metodeBayar.toLowerCase() == 'tunai';

    String lokasiJemput =
        (data['lokasi_jemput'] ?? 'Titik penjemputan sesuai peta').toString();
    String lokasiTujuan = (data['lokasi_tujuan'] ??
            data['lokasi_antar'] ??
            'Titik tujuan sesuai peta')
        .toString();
    String patokanJemput = (data['patokan_jemput'] ?? '').toString();
    String patokanTujuan = (data['patokan_tujuan'] ?? '').toString();

    String layanan = (data['layanan'] ??
            (data['tipe_layanan'] == 'send'
                ? 'Sahabat Send'
                : 'Sahabat Ride'))
        .toString();
    bool isSendOrder =
        (data['tipe_layanan'] ?? '').toString().toLowerCase() == 'send' ||
            layanan.toLowerCase().contains('send');

    String jarakAsli =
        data['jarak_tempuh']?.toString() ?? data['jarak']?.toString() ?? '- km';

    // Data Spesifikasi Paket Khusus Sahabat Send
    String kategoriBarang = (data['kategori_barang'] ?? 'Paket').toString();
    String estimasiBerat =
        (data['estimasi_berat'] ?? 'Kecil (< 5kg)').toString();
    String namaPenerima = (data['nama_penerima'] ?? '-').toString();
    String instruksiKhusus = (data['instruksi_khusus'] ?? '').toString();

    int hargaTotal = int.tryParse(data['harga']?.toString() ?? '0') ?? 0;
    int komisiPerusahaan = data['komisi_perusahaan'] != null
        ? (data['komisi_perusahaan'] as num).toInt()
        : ((hargaTotal * _persentaseKomisi) / 100).round();
    int pendapatanBersih = data['pendapatan_driver'] != null
        ? (data['pendapatan_driver'] as num).toInt()
        : (hargaTotal - komisiPerusahaan);

    IconData serviceIcon = Icons.two_wheeler_rounded;
    if (layanan.toLowerCase().contains('food')) {
      serviceIcon = Icons.restaurant_rounded;
    } else if (isSendOrder) {
      serviceIcon = Icons.inventory_2_rounded;
    }

    double timerProgress = _sisaDetik / _totalDetik;

    return Scaffold(
      backgroundColor: _surfaceBg,
      body: SafeArea(
        child: Column(
          children: [
            // 1. TOP CLEAN LIGHT DISPATCHER HEADER + PROGRESS BAR
            Container(
              color: _cardWhite,
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _softBlueBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _softBlueBorder),
                        ),
                        child: Icon(serviceIcon, color: _brandBlue, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    layanan.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                                if (isSendOrder) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _softBlueBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'KURIR PAKET',
                                      style: TextStyle(
                                        color: _brandBlue,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Estimasi Jarak Tempuh: $jarakAsli',
                              style: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _sisaDetik <= 5
                              ? const Color(0xFFFFF1F2)
                              : _softBlueBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _sisaDetik <= 5
                                ? const Color(0xFFFECDD3)
                                : _softBlueBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              color: _sisaDetik <= 5 ? _roseRed : _brandBlue,
                              size: 15,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${_sisaDetik}s',
                              style: TextStyle(
                                color: _sisaDetik <= 5 ? _roseRed : _brandBlue,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: timerProgress,
                      minHeight: 5,
                      backgroundColor: _borderLight,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _sisaDetik <= 5 ? _roseRed : _brandBlue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: _borderLight),

            // 2. KONTEN UTAMA
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // KARTU 1: PENDAPATAN BERSIH (BEBAS OVERFLOW 17PX)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _cardWhite,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              const Expanded(
                                child: Text(
                                  'PENDAPATAN BERSIH ANDA',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isTunai ? _softAmberBg : _softBlueBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isTunai ? 'TUNAI' : 'SAHABATPAY',
                                  style: TextStyle(
                                    color: isTunai ? _amberWarning : _brandBlue,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _formatRupiah(pendapatanBersih),
                            style: const TextStyle(
                              color: _emeraldGreen,
                              fontSize: 30,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1, color: _borderLight),
                          ),
                          _buildFinanceRow(
                            'Total Tarif Pelanggan',
                            _formatRupiah(hargaTotal),
                          ),
                          const SizedBox(height: 6),
                          _buildFinanceRow(
                            'Potongan Komisi Aplikasi ($_persentaseKomisi%)',
                            '- ${_formatRupiah(komisiPerusahaan)}',
                            valueColor: _roseRed,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isTunai
                                  ? _softAmberBg.withOpacity(0.5)
                                  : _softBlueBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isTunai
                                    ? const Color(0xFFFDE68A)
                                    : _softBlueBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  isTunai
                                      ? Icons.payments_outlined
                                      : Icons.verified_rounded,
                                  color: isTunai ? _amberWarning : _brandBlue,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isTunai
                                            ? 'Tagih Tunai: ${_formatRupiah(hargaTotal)}'
                                            : 'Non-Tunai • Jangan Tagih Uang ke Customer',
                                        style: const TextStyle(
                                          color: _textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isTunai
                                            ? 'Terima uang tunai dari pelanggan. Komisi $_persentaseKomisi% otomatis dipotong dari saldo dompet saat selesai.'
                                            : 'Sudah lunas via SahabatPay. Pendapatan bersih ${_formatRupiah(pendapatanBersih)} masuk ke dompet saat selesai.',
                                        style: const TextStyle(
                                          color: _textSecondary,
                                          fontSize: 11.5,
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // KARTU 2: KHUSUS SAHABAT SEND (SPESIFIKASI BARANG & PENERIMA)
                    if (isSendOrder) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _cardWhite,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _softBlueBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  color: _brandBlue,
                                  size: 18,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Spesifikasi Paket Kiriman',
                                  style: TextStyle(
                                    color: _textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _buildSpecBadge(
                                  Icons.category_outlined,
                                  'Jenis: $kategoriBarang',
                                ),
                                _buildSpecBadge(
                                  Icons.scale_outlined,
                                  'Bobot: $estimasiBerat',
                                ),
                                _buildSpecBadge(
                                  Icons.person_pin_circle_outlined,
                                  'Penerima: $namaPenerima',
                                ),
                              ],
                            ),
                            if (instruksiKhusus.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _surfaceBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _borderLight),
                                ),
                                child: Text(
                                  'Catatan Kurir: "$instruksiKhusus"',
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // KARTU 3: RUTE PENJEMPUTAN & TUJUAN
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: _cardWhite,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Column(
                            children: [
                              const SizedBox(height: 4),
                              const Icon(
                                Icons.radio_button_checked_rounded,
                                color: _brandBlue,
                                size: 16,
                              ),
                              Container(
                                width: 2,
                                height: 44,
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                color: _borderLight,
                              ),
                              const Icon(
                                Icons.location_on_rounded,
                                color: _roseRed,
                                size: 16,
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isSendOrder
                                      ? 'TITIK JEMPUT PAKET'
                                      : 'LOKASI PENJEMPUTAN',
                                  style: const TextStyle(
                                    color: _brandBlue,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  lokasiJemput,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                if (patokanJemput.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Patokan: $patokanJemput',
                                    style: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),
                                Text(
                                  isSendOrder
                                      ? 'TUJUAN ANTAR ($namaPenerima)'
                                      : 'LOKASI TUJUAN',
                                  style: const TextStyle(
                                    color: _roseRed,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  lokasiTujuan,
                                  style: const TextStyle(
                                    color: _textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                if (patokanTujuan.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    'Patokan: $patokanTujuan',
                                    style: const TextStyle(
                                      color: _textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 12),

                    // KARTU 4: PROFIL PELANGGAN / PENGIRIM (DENGAN SKELETON)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: _cardWhite,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _borderLight),
                      ),
                      child: _isLoadingProfile
                          ? Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: const BoxDecoration(
                                    color: _borderLight,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 140,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: _borderLight,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      width: 90,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: _borderLight,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                CircleAvatar(
                                  radius: 23,
                                  backgroundColor: _softBlueBg,
                                  backgroundImage: _liveFotoCustomer.isNotEmpty
                                      ? NetworkImage(_liveFotoCustomer)
                                      : null,
                                  child: _liveFotoCustomer.isEmpty
                                      ? const Icon(
                                          Icons.person_rounded,
                                          color: _brandBlue,
                                          size: 24,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        namaCustomer,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w800,
                                          color: _textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.star_rounded,
                                            color: Color(0xFFF59E0B),
                                            size: 16,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '$_liveRating ($_liveJumlahReview ulasan)',
                                            style: const TextStyle(
                                              color: _textSecondary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. BOTTOM ACTION BAR
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: _cardWhite,
                border: Border(top: BorderSide(color: _borderLight)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        side: const BorderSide(color: _borderLight, width: 1.5),
                      ),
                      onPressed: () {
                        _timer?.cancel();
                        Navigator.pop(context);
                      },
                      child: const Text(
                        'Lewati',
                        style: TextStyle(
                          color: _textSecondary,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _brandBlue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      onPressed: _isLoading ? null : _terimaOrderan,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              'Terima Order • ${_formatRupiah(pendapatanBersih)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpecBadge(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _softBlueBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _brandBlue),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              color: _textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinanceRow(
    String label,
    String value, {
    Color valueColor = _textPrimary,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}