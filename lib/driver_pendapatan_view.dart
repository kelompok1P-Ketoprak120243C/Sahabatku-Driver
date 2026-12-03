import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import 'driver_tarik_saldo_view.dart';

class DriverPendapatanView extends StatefulWidget {
  final String driverId;

  const DriverPendapatanView({super.key, required this.driverId});

  @override
  State<DriverPendapatanView> createState() => _DriverPendapatanViewState();
}

class _DriverPendapatanViewState extends State<DriverPendapatanView> {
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
  static const Color _amberCash = Color(0xFFD97706);
  static const Color _softAmberBg = Color(0xFFFEF3C7);
  static const Color _roseRed = Color(0xFFE11D48);

  static const int _saldoMengendapWajib = 20000;

  String _selectedFilter = 'Semua';

  String _formatRupiah(int nominal) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(nominal);
  }

  String _formatWaktu(Timestamp? timestamp) {
    if (timestamp == null) return '-';
    DateTime date = timestamp.toDate();
    return DateFormat('dd MMM yyyy • HH:mm').format(date);
  }

  Map<String, int> _extractOrderFinancials(Map<String, dynamic> data) {
    int hargaTotal = (data['harga'] as num?)?.toInt() ?? 0;
    int pct = (data['persentase_komisi'] as num?)?.toInt() ?? 10;
    int komisi = (data['komisi_perusahaan'] as num?)?.toInt() ??
        ((hargaTotal * pct) / 100).round();
    int bersih =
        (data['pendapatan_driver'] as num?)?.toInt() ?? (hargaTotal - komisi);
    int tip = (data['tip_driver'] as num?)?.toInt() ?? 0;
    return {
      'kotor': hargaTotal,
      'komisi': komisi,
      'bersih': bersih,
      'pct': pct,
      'tip': tip,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surfaceBg,
      appBar: AppBar(
        title: const Text(
          'Pendapatan & Dompet Mitra',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 17,
            letterSpacing: -0.3,
          ),
        ),
        backgroundColor: _cardWhite,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          DriverTarikSaldoView(driverId: widget.driverId),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _softBlueBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _softBlueBorder),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 15,
                        color: _brandBlue,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Tarik Saldo',
                        style: TextStyle(
                          color: _brandBlue,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _borderLight),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('orders')
            .where('id_driver', isEqualTo: widget.driverId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _PendapatanSkeleton();
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Gagal memuat data pendapatan.'),
            );
          }

          var orderDocs = snapshot.data?.docs ?? [];

          var riwayatSelesai = orderDocs.where((doc) {
            var data = doc.data() as Map<String, dynamic>;
            return (data['status'] ?? '').toString().toLowerCase() == 'selesai';
          }).toList();

          riwayatSelesai.sort((a, b) {
            var mapA = a.data() as Map<String, dynamic>;
            var mapB = b.data() as Map<String, dynamic>;
            Timestamp timeA =
                mapA['waktu_pesan'] ?? mapA['timestamp'] ?? Timestamp.now();
            Timestamp timeB =
                mapB['waktu_pesan'] ?? mapB['timestamp'] ?? Timestamp.now();
            return timeB.compareTo(timeA);
          });

          int totalKotor = 0;
          int totalKomisi = 0;
          int totalBersih = 0;
          int totalUangTunaiDiterima = 0;
          int totalKomisiDariTunai = 0;
          int totalMasukSahabatPay = 0;
          int totalTipDiterima = 0;

          for (var doc in riwayatSelesai) {
            var data = doc.data() as Map<String, dynamic>;
            var fin = _extractOrderFinancials(data);
            String metode =
                (data['metode_pembayaran'] ?? 'Tunai').toString().toLowerCase();

            totalKotor += fin['kotor']!;
            totalKomisi += fin['komisi']!;
            totalBersih += fin['bersih']!;
            totalTipDiterima += fin['tip']!;

            if (metode == 'tunai') {
              totalUangTunaiDiterima += fin['kotor']!;
              totalKomisiDariTunai += fin['komisi']!;
            } else {
              totalMasukSahabatPay += fin['bersih']!;
            }
          }

          var filteredList = riwayatSelesai.where((doc) {
            if (_selectedFilter == 'Semua') return true;
            var d = doc.data() as Map<String, dynamic>;
            String metode = (d['metode_pembayaran'] ?? 'Tunai').toString();
            return metode.toLowerCase() == _selectedFilter.toLowerCase();
          }).toList();

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _buildCleanFinancialSummaryCard(
                  totalBersih: totalBersih,
                  totalKotor: totalKotor,
                  totalKomisi: totalKomisi,
                  totalTarikan: riwayatSelesai.length,
                  tunaiDiterima: totalUangTunaiDiterima,
                  komisiTunai: totalKomisiDariTunai,
                  nonTunaiMasuk: totalMasukSahabatPay,
                  totalTip: totalTipDiterima,
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Rincian Perjalanan & Bagi Hasil',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: _textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _buildFilterChip('Semua'),
                          const SizedBox(width: 8),
                          _buildFilterChip('Tunai'),
                          const SizedBox(width: 8),
                          _buildFilterChip('SahabatPay'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              filteredList.isEmpty
                  ? SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                        child: Container(
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: _cardWhite,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: _borderLight),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.receipt_long_outlined,
                                size: 48,
                                color: _textSecondary.withOpacity(0.4),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Belum ada riwayat transaksi selesai\npada kategori ini.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          var dataOrder = filteredList[index].data()
                              as Map<String, dynamic>;
                          return _buildDetailedOrderCard(
                            dataOrder,
                            filteredList[index].id,
                          );
                        },
                        childCount: filteredList.length,
                      ),
                    ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCleanFinancialSummaryCard({
    required int totalBersih,
    required int totalKotor,
    required int totalKomisi,
    required int totalTarikan,
    required int tunaiDiterima,
    required int komisiTunai,
    required int nonTunaiMasuk,
    required int totalTip,
  }) {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Saldo Dompet Real-Time (Bebas Masuk Uang Tunai)
          StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('active_drivers')
                .doc(widget.driverId)
                .snapshots(),
            builder: (context, walletSnap) {
              final Map<String, dynamic> wData =
                  (walletSnap.data?.data() as Map<String, dynamic>?) ?? {};
              final int saldoDb = (wData['saldo'] as num?)?.toInt() ?? 0;

              // Rumus Saldo Dompet Non-Tunai Murni (SahabatPay Bersih + Tip - Komisi Tunai)
              final int saldoSeharusnya =
                  (nonTunaiMasuk + totalTip - komisiTunai).clamp(0, 999999999);

              final int bisaDitarik =
                  (saldoDb - _saldoMengendapWajib).clamp(0, saldoDb);

              return Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: _softBlueBg,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(19)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _softBlueBorder),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: _brandBlue,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'SALDO DOMPET MITRA AKTIF (NON-TUNAI)',
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _formatRupiah(saldoDb),
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                'Bisa ditarik: ${_formatRupiah(bisaDitarik)} (Wajib sisa Rp 20.000)',
                                style: const TextStyle(
                                  color: _brandBlue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    // Jika saldo di DB masih kelebihan gara-gara bug order Tunai lama, tampilkan tombol sinkronisasi 1x klik
                    if (saldoDb > (nonTunaiMasuk + totalTip + 50000)) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _softBlueBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.sync_problem_rounded,
                              size: 16,
                              color: _amberCash,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sesuaikan ke Saldo Non-Tunai murni (${_formatRupiah(saldoSeharusnya)})?',
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () async {
                                await FirebaseFirestore.instance
                                    .collection('active_drivers')
                                    .doc(widget.driverId)
                                    .update({'saldo': saldoSeharusnya});
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _brandBlue,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Sesuaikan',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'TOTAL PENDAPATAN BERSIH (90%)',
                        style: TextStyle(
                          color: _textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _softGreenBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$totalTarikan Order Selesai',
                        style: const TextStyle(
                          color: _emeraldGreen,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  children: [
                    Text(
                      _formatRupiah(totalBersih),
                      style: const TextStyle(
                        color: _textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.6,
                      ),
                    ),
                    if (totalTip > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '+ Tip ${_formatRupiah(totalTip)}',
                          style: const TextStyle(
                            color: _emeraldGreen,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _surfaceBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderLight),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildSummaryColumn(
                          'Tarif Kotor (100%)',
                          _formatRupiah(totalKotor),
                          _textPrimary,
                        ),
                      ),
                      Container(width: 1, height: 30, color: _borderLight),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildSummaryColumn(
                          'Komisi Aplikasi (10%)',
                          '- ${_formatRupiah(totalKomisi)}',
                          _roseRed,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _softAmberBg.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tunai Diterima di Tangan',
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _formatRupiah(tunaiDiterima),
                              style: const TextStyle(
                                color: _amberCash,
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _softBlueBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _softBlueBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Masuk Dompet SahabatPay',
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _formatRupiah(nonTunaiMasuk),
                              style: const TextStyle(
                                color: _brandBlue,
                                fontWeight: FontWeight.w900,
                                fontSize: 13.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Tombol Bawah (Sudah pakai Expanded agar bebas overflow 4.8px)
          InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      DriverTarikSaldoView(driverId: widget.driverId),
                ),
              );
            },
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(19)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                color: _brandBlue,
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(19)),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.send_to_mobile_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tarik Saldo ke Rekening & Riwayat Penarikan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryColumn(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: 14.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final bool isSelected = _selectedFilter == label;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = label),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? _softBlueBg : _cardWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? _brandBlue : _borderLight,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? _brandBlue : _textSecondary,
            fontWeight: FontWeight.w800,
            fontSize: 12.5,
          ),
        ),
      ),
    );
  }

  Widget _buildDetailedOrderCard(
    Map<String, dynamic> dataOrder,
    String orderId,
  ) {
    String namaCustomer =
        (dataOrder['nama_customer'] ?? 'Pelanggan').toString();
    String lokasiJemput = (dataOrder['lokasi_jemput'] ?? '-').toString();
    String lokasiTujuan =
        (dataOrder['lokasi_tujuan'] ?? dataOrder['lokasi_antar'] ?? '-')
            .toString();
    String jarak = dataOrder['jarak_tempuh']?.toString() ?? '-';
    String layanan = (dataOrder['layanan'] ??
            (dataOrder['tipe_layanan'] == 'send'
                ? 'Sahabat Send'
                : 'Sahabat Ride'))
        .toString();
    Timestamp? waktuPesan =
        dataOrder['waktu_pesan'] ?? dataOrder['timestamp'];
    String metodePembayaran =
        (dataOrder['metode_pembayaran'] ?? 'Tunai').toString();
    bool isTunai = metodePembayaran.toLowerCase() == 'tunai';

    var fin = _extractOrderFinancials(dataOrder);
    int hargaTotal = fin['kotor']!;
    int komisi = fin['komisi']!;
    int bersih = fin['bersih']!;
    int pct = fin['pct']!;
    int tip = fin['tip']!;

    IconData serviceIcon = Icons.two_wheeler_rounded;
    if (layanan.toLowerCase().contains('food')) {
      serviceIcon = Icons.restaurant_rounded;
    } else if (layanan.toLowerCase().contains('send')) {
      serviceIcon = Icons.inventory_2_rounded;
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: _cardWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _borderLight),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showOrderReceiptBottomSheet(
          orderId: orderId,
          layanan: layanan,
          namaCustomer: namaCustomer,
          lokasiJemput: lokasiJemput,
          lokasiTujuan: lokasiTujuan,
          jarak: jarak,
          waktu: _formatWaktu(waktuPesan),
          metode: metodePembayaran,
          hargaTotal: hargaTotal,
          komisi: komisi,
          bersih: bersih,
          pct: pct,
          tip: tip,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Baris Atas (Sudah pakai Expanded agar tidak pernah overflow 36px)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _softBlueBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(serviceIcon, color: _brandBlue, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$layanan • $jarak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: _textPrimary,
                          ),
                        ),
                        Text(
                          _formatWaktu(waktuPesan),
                          style: const TextStyle(
                            color: _textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isTunai ? _softAmberBg : _softBlueBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isTunai ? 'Tunai' : 'SahabatPay',
                          style: TextStyle(
                            color: isTunai ? _amberCash : _brandBlue,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (tip > 0) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _softGreenBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '+Tip ${_formatRupiah(tip)}',
                            style: const TextStyle(
                              color: _emeraldGreen,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Pelanggan: $namaCustomer',
                style: const TextStyle(
                  color: _textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '$lokasiJemput ➔ $lokasiTujuan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _textSecondary, fontSize: 12.5),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: _borderLight),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _surfaceBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildMiniStat(
                      isTunai ? 'Tagih Tunai' : 'Tarif Order',
                      _formatRupiah(hargaTotal),
                      _textPrimary,
                    ),
                    _buildMiniStat(
                      'Komisi ($pct%)',
                      '-${_formatRupiah(komisi)}',
                      _roseRed,
                    ),
                    _buildMiniStat(
                      'Pendapatan Bersih',
                      '+${_formatRupiah(bersih)}',
                      _emeraldGreen,
                      alignEnd: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniStat(
    String label,
    String value,
    Color color, {
    bool alignEnd = false,
  }) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: _textSecondary, fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  void _showOrderReceiptBottomSheet({
    required String orderId,
    required String layanan,
    required String namaCustomer,
    required String lokasiJemput,
    required String lokasiTujuan,
    required String jarak,
    required String waktu,
    required String metode,
    required int hargaTotal,
    required int komisi,
    required int bersih,
    required int pct,
    required int tip,
  }) {
    bool isTunai = metode.toLowerCase() == 'tunai';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Struk Rincian Pendapatan Mitra',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  Text(
                    '#${orderId.substring(0, orderId.length > 8 ? 8 : orderId.length)}',
                    style: const TextStyle(
                      color: _textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$layanan ($jarak) • $waktu',
                style: const TextStyle(color: _textSecondary, fontSize: 12.5),
              ),
              const Divider(height: 24, color: _borderLight),
              _buildReceiptRow('Pelanggan', namaCustomer),
              const SizedBox(height: 8),
              _buildReceiptRow('Metode Pembayaran', metode),
              const SizedBox(height: 8),
              _buildReceiptRow(
                'Tarif Dibayar Customer (100%)',
                _formatRupiah(hargaTotal),
              ),
              const SizedBox(height: 8),
              _buildReceiptRow(
                'Potongan Komisi Perusahaan ($pct%)',
                '- ${_formatRupiah(komisi)}',
                valueColor: _roseRed,
              ),
              if (tip > 0) ...[
                const SizedBox(height: 8),
                _buildReceiptRow(
                  'Tip Apresiasi Pelanggan (100%)',
                  '+ ${_formatRupiah(tip)}',
                  valueColor: _emeraldGreen,
                ),
              ],
              const Divider(height: 24, color: _borderLight),
              _buildReceiptRow(
                'Pendapatan Bersih Driver (${100 - pct}%)',
                _formatRupiah(bersih + tip),
                valueColor: _emeraldGreen,
                isBold: true,
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _surfaceBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _borderLight),
                ),
                child: Text(
                  isTunai
                      ? 'Catatan Tunai: Anda menerima uang tunai ${_formatRupiah(hargaTotal)} langsung dari pelanggan, sehingga saldo dompet digital Anda hanya dipotong komisi ${_formatRupiah(komisi)}.'
                      : 'Catatan Non-Tunai: Pembayaran lunas via SahabatPay. Saldo bersih ${_formatRupiah(bersih)} otomatis masuk ke dompet digital Anda.',
                  style: const TextStyle(
                    color: _textSecondary,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReceiptRow(
    String label,
    String value, {
    Color valueColor = _textPrimary,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isBold ? _textPrimary : _textSecondary,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
            fontSize: isBold ? 14 : 13,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
            fontSize: isBold ? 15.5 : 13,
          ),
        ),
      ],
    );
  }
}

class _PendapatanSkeleton extends StatefulWidget {
  const _PendapatanSkeleton();

  @override
  State<_PendapatanSkeleton> createState() => _PendapatanSkeletonState();
}

class _PendapatanSkeletonState extends State<_PendapatanSkeleton>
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
        _box(height: 240, radius: 20),
        const SizedBox(height: 16),
        _box(height: 36, width: 220, radius: 18),
        const SizedBox(height: 12),
        _box(height: 130, radius: 18),
        const SizedBox(height: 12),
        _box(height: 130, radius: 18),
      ],
    );
  }
}