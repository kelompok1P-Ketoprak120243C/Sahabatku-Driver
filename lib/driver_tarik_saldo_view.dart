import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class DriverTarikSaldoView extends StatefulWidget {
  final String driverId;

  const DriverTarikSaldoView({super.key, required this.driverId});

  @override
  State<DriverTarikSaldoView> createState() => _DriverTarikSaldoViewState();
}

class _DriverTarikSaldoViewState extends State<DriverTarikSaldoView> {
  static const Color _brandBlue = Color(0xFF0085FF);
  static const Color _softBlueBg = Color(0xFFF0F7FF);
  static const Color _softBlueBorder = Color(0xFFBAE6FD);
  static const Color _textPrimary = Color(0xFF1E293B);
  static const Color _textSecondary = Color(0xFF64748B);
  static const Color _bgSlate = Color(0xFFF8FAFC);
  static const Color _borderLight = Color(0xFFE2E8F0);
  static const Color _emeraldGreen = Color(0xFF16A34A);
  static const Color _softGreenBg = Color(0xFFECFDF5);
  static const Color _amberOrange = Color(0xFFD97706);
  static const Color _softAmberBg = Color(0xFFFEF3C7);
  static const Color _roseRed = Color(0xFFE11D48);

  static const int _saldoMengendapWajib = 20000;
  static const int _minimalPenarikan = 10000;

  final TextEditingController _nominalCtrl = TextEditingController();
  final TextEditingController _noRekCtrl = TextEditingController();
  final TextEditingController _atasNamaCtrl = TextEditingController();
  final TextEditingController _bankLainCtrl = TextEditingController();

  String _selectedBank = 'JAGO';
  bool _useRegisteredAccount = true;
  bool _initialLoaded = false;
  int _inputNominal = 0;
  bool _isSubmitting = false;

  // Daftar Bank & E-Wallet Populer + Opsi Bank Lainnya
  final List<String> _bankOptions = [
    'JAGO',
    'BRI',
    'BCA',
    'Mandiri',
    'BNI',
    'BSI',
    'SeaBank',
    'Bank BJB',
    'DANA',
    'GoPay',
    'OVO',
    'ShopeePay',
    'Bank Lainnya',
  ];

  final List<int> _presetAmounts = [20000, 50000, 100000, 200000];

  @override
  void dispose() {
    _nominalCtrl.dispose();
    _noRekCtrl.dispose();
    _atasNamaCtrl.dispose();
    _bankLainCtrl.dispose();
    super.dispose();
  }

  String _formatRupiah(num number) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(number);
  }

  String _formatThousand(int number) {
    return number.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]}.',
        );
  }

  String _formatWaktu(Timestamp? ts) {
    if (ts == null) return 'Baru saja';
    return DateFormat('dd MMM yyyy • HH:mm').format(ts.toDate());
  }

  void _pilihNominal(int amount) {
    setState(() {
      _inputNominal = amount;
      _nominalCtrl.text = _formatThousand(amount);
    });
  }

  void _onNominalChanged(String val) {
    final String clean = val.replaceAll('.', '').replaceAll(',', '').trim();
    final int parsed = int.tryParse(clean) ?? 0;
    setState(() => _inputNominal = parsed);
  }

  void _terapkanRekeningTerdaftar(
    String regBank,
    String regNoRek,
    String regAtasNama,
  ) {
    setState(() {
      _useRegisteredAccount = true;
      if (_bankOptions.contains(regBank.toUpperCase())) {
        _selectedBank = regBank.toUpperCase();
      } else if (_bankOptions.contains(regBank)) {
        _selectedBank = regBank;
      } else {
        _selectedBank = 'Bank Lainnya';
        _bankLainCtrl.text = regBank;
      }
      _noRekCtrl.text = regNoRek;
      _atasNamaCtrl.text = regAtasNama;
    });
  }

  Future<void> _ajukanPenarikan({
    required int saldoSaatIni,
    required String namaDriver,
  }) async {
    final int maksBisaDitarik =
        (saldoSaatIni - _saldoMengendapWajib).clamp(0, saldoSaatIni);

    final String bankFinal = _selectedBank == 'Bank Lainnya'
        ? _bankLainCtrl.text.trim().toUpperCase()
        : _selectedBank;

    if (_inputNominal < _minimalPenarikan) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Minimal penarikan adalah ${_formatRupiah(_minimalPenarikan)}.',
          ),
          backgroundColor: _roseRed,
        ),
      );
      return;
    }

    if (_inputNominal > maksBisaDitarik) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Nominal melebihi batas! Wajib menyisakan ${_formatRupiah(_saldoMengendapWajib)} di dompet.',
          ),
          backgroundColor: _roseRed,
        ),
      );
      return;
    }

    if (bankFinal.isEmpty ||
        _noRekCtrl.text.trim().isEmpty ||
        _atasNamaCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nama bank, nomor rekening, dan nama pemilik rekening wajib diisi!',
          ),
          backgroundColor: _roseRed,
        ),
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);

    try {
      final db = FirebaseFirestore.instance;
      final driverRef = db.collection('active_drivers').doc(widget.driverId);
      final withdrawRef = db.collection('driver_withdrawals').doc();

      await db.runTransaction((transaction) async {
        final driverSnap = await transaction.get(driverRef);
        final Map<String, dynamic> dData = driverSnap.data() ?? {};
        final int liveSaldo = (dData['saldo'] as num?)?.toInt() ?? 0;
        final int liveBisaDitarik = liveSaldo - _saldoMengendapWajib;

        if (_inputNominal > liveBisaDitarik) {
          throw Exception(
            'Saldo tidak mencukupi (Wajib menyisakan Rp 20.000 di dompet).',
          );
        }

        final int saldoAkhir = liveSaldo - _inputNominal;

        // 1. Potong saldo dompet driver
        transaction.set(
          driverRef,
          {'saldo': saldoAkhir},
          SetOptions(merge: true),
        );

        // 2. Simpan riwayat penarikan dengan estimasi 1x24 jam
        transaction.set(withdrawRef, {
          'id_driver': widget.driverId,
          'nama_driver': namaDriver,
          'nominal': _inputNominal,
          'bank': bankFinal,
          'nomor_rekening': _noRekCtrl.text.trim(),
          'atas_nama': _atasNamaCtrl.text.trim(),
          'estimasi': 'Maksimal 1x24 Jam',
          'saldo_awal': liveSaldo,
          'saldo_akhir': saldoAkhir,
          'status': 'diproses',
          'created_at': FieldValue.serverTimestamp(),
        });
      });

      if (!mounted) return;
      final int ditarik = _inputNominal;
      setState(() {
        _inputNominal = 0;
        _nominalCtrl.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Penarikan ${_formatRupiah(ditarik)} ke $bankFinal berhasil diajukan! Estimasi cair maks. 1x24 jam.',
          ),
          backgroundColor: _emeraldGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengajukan penarikan: $e'),
          backgroundColor: _roseRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSlate,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: _textPrimary,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Tarik Saldo & Riwayat Pencairan',
          style: TextStyle(
            color: _textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 16.5,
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
            return const _WithdrawSkeleton();
          }

          final Map<String, dynamic> data =
              (driverSnap.data?.data() as Map<String, dynamic>?) ?? {};
          final int saldoTotal = (data['saldo'] as num?)?.toInt() ?? 0;
          final String namaDriver =
              (data['name'] ?? data['nama'] ?? 'Mitra Driver').toString();
          final int saldoBisaDitarik =
              (saldoTotal - _saldoMengendapWajib).clamp(0, saldoTotal);

          // Baca data rekening dari pendaftaran (nama_bank, no_rekening, nama_rekening)
          final String regBank =
              (data['nama_bank'] ?? data['bank_pencairan'] ?? 'JAGO')
                  .toString()
                  .trim();
          final String regNoRek =
              (data['no_rekening'] ?? data['rekening_pencairan'] ?? '')
                  .toString()
                  .trim();
          final String regAtasNama =
              (data['nama_rekening'] ?? namaDriver).toString().trim();

          if (!_initialLoaded && data.isNotEmpty) {
            _initialLoaded = true;
            if (_bankOptions.contains(regBank.toUpperCase())) {
              _selectedBank = regBank.toUpperCase();
            } else if (_bankOptions.contains(regBank)) {
              _selectedBank = regBank;
            } else if (regBank.isNotEmpty) {
              _selectedBank = 'Bank Lainnya';
              _bankLainCtrl.text = regBank;
            }
            _noRekCtrl.text = regNoRek;
            _atasNamaCtrl.text = regAtasNama;
          }

          final bool isNominalValid = _inputNominal >= _minimalPenarikan &&
              _inputNominal <= saldoBisaDitarik;

          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. KARTU SALDO BISA DITARIK & SALDO MENGENDAP RP 20.000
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
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'SALDO BISA DITARIK SAAT INI',
                                  style: TextStyle(
                                    color: _textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatRupiah(saldoBisaDitarik),
                                  style: const TextStyle(
                                    color: _brandBlue,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (saldoBisaDitarik >= _minimalPenarikan)
                            InkWell(
                              onTap: () => _pilihNominal(saldoBisaDitarik),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: _softBlueBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _softBlueBorder),
                                ),
                                child: const Text(
                                  'Tarik Semua',
                                  style: TextStyle(
                                    color: _brandBlue,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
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
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total Saldo Dompet',
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _formatRupiah(saldoTotal),
                                style: const TextStyle(
                                  color: _textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'Saldo Mengendap Wajib',
                                style: TextStyle(
                                  color: _textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _formatRupiah(_saldoMengendapWajib),
                                style: const TextStyle(
                                  color: _amberOrange,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _softBlueBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 16,
                              color: _brandBlue,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Wajib menyisakan saldo Rp 20.000 untuk cadangan komisi order Tunai. Estimasi dana cair ke rekening maksimal 1x24 jam.',
                                style: TextStyle(
                                  color: _textPrimary,
                                  fontSize: 11.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w600,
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

                // 2. REKENING PENCAIRAN (OTOMATIS DARI PENDAFTARAN ATAU BANK LAIN)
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
                      const Text(
                        'Rekening Tujuan Pencairan',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Pilihan Mode: Rekening Terdaftar vs Bank Lain
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () => _terapkanRekeningTerdaftar(
                                regBank,
                                regNoRek,
                                regAtasNama,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: _useRegisteredAccount
                                      ? _softBlueBg
                                      : _bgSlate,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _useRegisteredAccount
                                        ? _brandBlue
                                        : _borderLight,
                                    width: _useRegisteredAccount ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.verified_user_outlined,
                                      size: 15,
                                      color: _useRegisteredAccount
                                          ? _brandBlue
                                          : _textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Rekening Terdaftar',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _useRegisteredAccount
                                              ? _brandBlue
                                              : _textSecondary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _useRegisteredAccount = false;
                                });
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: !_useRegisteredAccount
                                      ? _softBlueBg
                                      : _bgSlate,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: !_useRegisteredAccount
                                        ? _brandBlue
                                        : _borderLight,
                                    width: !_useRegisteredAccount ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.swap_horiz_rounded,
                                      size: 16,
                                      color: !_useRegisteredAccount
                                          ? _brandBlue
                                          : _textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Cairkan ke Bank Lain',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: !_useRegisteredAccount
                                              ? _brandBlue
                                              : _textSecondary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      if (_useRegisteredAccount && regNoRek.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: _softBlueBg.withOpacity(0.6),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _softBlueBorder),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.account_balance_rounded,
                                  color: _brandBlue,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          'Bank $regBank',
                                          style: const TextStyle(
                                            color: _brandBlue,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _softGreenBg,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            'Utama',
                                            style: TextStyle(
                                              color: _emeraldGreen,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      regNoRek,
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                    Text(
                                      'a.n. $regAtasNama',
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        const Text(
                          'Pilih Bank / E-Wallet Tujuan:',
                          style: TextStyle(
                            color: _textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _bankOptions.map((bank) {
                              final bool selected = _selectedBank == bank;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => _selectedBank = bank),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: selected ? _softBlueBg : _bgSlate,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: selected
                                            ? _brandBlue
                                            : _borderLight,
                                        width: selected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Text(
                                      bank,
                                      style: TextStyle(
                                        color: selected
                                            ? _brandBlue
                                            : _textSecondary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        if (_selectedBank == 'Bank Lainnya') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: _bankLainCtrl,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                            decoration: InputDecoration(
                              labelText:
                                  'Ketik Nama Bank (Cth: Permata, CIMB Niaga, Danamon)',
                              labelStyle: const TextStyle(
                                color: _textSecondary,
                                fontSize: 12.5,
                              ),
                              filled: true,
                              fillColor: _bgSlate,
                              prefixIcon: const Icon(
                                Icons.account_balance_outlined,
                                color: _brandBlue,
                                size: 19,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide:
                                    const BorderSide(color: _borderLight),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: _brandBlue,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          controller: _noRekCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Nomor Rekening / E-Wallet Tujuan',
                            labelStyle: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                            filled: true,
                            fillColor: _bgSlate,
                            prefixIcon: const Icon(
                              Icons.credit_card_rounded,
                              color: _brandBlue,
                              size: 19,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: _borderLight),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _brandBlue,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _atasNamaCtrl,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Atas Nama Pemilik Rekening',
                            labelStyle: const TextStyle(
                              color: _textSecondary,
                              fontSize: 12.5,
                            ),
                            filled: true,
                            fillColor: _bgSlate,
                            prefixIcon: const Icon(
                              Icons.person_outline_rounded,
                              color: _brandBlue,
                              size: 19,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: _borderLight),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: _brandBlue,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // 3. INPUT NOMINAL PENARIKAN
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
                      const Text(
                        'Nominal Penarikan Saldo',
                        style: TextStyle(
                          color: _textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: _presetAmounts.map((amt) {
                          final bool active = _inputNominal == amt;
                          final bool enabled = amt <= saldoBisaDitarik;
                          return Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: InkWell(
                                onTap:
                                    enabled ? () => _pilihNominal(amt) : null,
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? _softBlueBg
                                        : enabled
                                            ? _bgSlate
                                            : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color:
                                          active ? _brandBlue : _borderLight,
                                    ),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${amt ~/ 1000}Rb',
                                      style: TextStyle(
                                        color: active
                                            ? _brandBlue
                                            : enabled
                                                ? _textPrimary
                                                : const Color(0xFFCBD5E1),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _bgSlate,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _borderLight),
                        ),
                        child: Row(
                          children: [
                            const Text(
                              'Rp',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: _textPrimary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _nominalCtrl,
                                onChanged: _onNominalChanged,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: _textPrimary,
                                ),
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _inputNominal > saldoBisaDitarik
                            ? 'Melebihi batas saldo bisa ditarik (${_formatRupiah(saldoBisaDitarik)})'
                            : 'Min. Rp 10.000 • Sisa saldo dompet: ${_formatRupiah((saldoTotal - _inputNominal).clamp(0, saldoTotal))} • Estimasi cair maks. 1x24 jam',
                        style: TextStyle(
                          color: _inputNominal > saldoBisaDitarik
                              ? _roseRed
                              : _textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _brandBlue,
                            disabledBackgroundColor: const Color(0xFFCBD5E1),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: (isNominalValid && !_isSubmitting)
                              ? () => _ajukanPenarikan(
                                    saldoSaatIni: saldoTotal,
                                    namaDriver: namaDriver,
                                  )
                              : null,
                          icon: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_to_mobile_rounded,
                                  size: 19,
                                ),
                          label: Text(
                            _isSubmitting
                                ? 'Memproses Penarikan...'
                                : 'Ajukan Tarik Saldo (Maks. 1x24 Jam)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // 4. RIWAYAT PENARIKAN SALDO KE REKENING
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    'Riwayat Penarikan ke Rekening',
                    style: TextStyle(
                      color: _textPrimary,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('driver_withdrawals')
                      .where('id_driver', isEqualTo: widget.driverId)
                      .snapshots(),
                  builder: (context, wSnap) {
                    if (wSnap.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: CircularProgressIndicator(color: _brandBlue),
                        ),
                      );
                    }

                    final docs = wSnap.data?.docs ?? [];
                    final sortedDocs = [...docs];
                    sortedDocs.sort((a, b) {
                      final Map<String, dynamic> mA =
                          a.data() as Map<String, dynamic>;
                      final Map<String, dynamic> mB =
                          b.data() as Map<String, dynamic>;
                      final Timestamp tA = mA['created_at'] ?? Timestamp.now();
                      final Timestamp tB = mB['created_at'] ?? Timestamp.now();
                      return tB.compareTo(tA);
                    });

                    if (sortedDocs.isEmpty) {
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: _borderLight),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 40,
                              color: Color(0xFF94A3B8),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'Belum ada riwayat penarikan saldo ke rekening.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _textSecondary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      children: sortedDocs.map((doc) {
                        final Map<String, dynamic> item =
                            doc.data() as Map<String, dynamic>;
                        final int nominal =
                            (item['nominal'] as num?)?.toInt() ?? 0;
                        final String bank =
                            (item['bank'] ?? 'Bank').toString();
                        final String noRek =
                            (item['nomor_rekening'] ?? '-').toString();
                        final String atasNama =
                            (item['atas_nama'] ?? '-').toString();
                        final String status = (item['status'] ?? 'diproses')
                            .toString()
                            .toLowerCase();
                        final Timestamp? createdAt =
                            item['created_at'] as Timestamp?;

                        final bool isSuccess =
                            status == 'berhasil' || status == 'selesai';
                        final bool isRejected =
                            status == 'ditolak' || status == 'gagal';

                        final Color badgeBg = isSuccess
                            ? _softGreenBg
                            : isRejected
                                ? const Color(0xFFFFF1F2)
                                : _softAmberBg;
                        final Color badgeText = isSuccess
                            ? _emeraldGreen
                            : isRejected
                                ? _roseRed
                                : _amberOrange;
                        final String statusLabel = isSuccess
                            ? 'Berhasil Ditransfer'
                            : isRejected
                                ? 'Ditolak'
                                : 'Diproses (Maks. 1x24 Jam)';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: _borderLight),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: _softBlueBg,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.account_balance_rounded,
                                  color: _brandBlue,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$bank • $noRek',
                                      style: const TextStyle(
                                        color: _textPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'a.n. $atasNama • ${_formatWaktu(createdAt)}',
                                      style: const TextStyle(
                                        color: _textSecondary,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '- ${_formatRupiah(nominal)}',
                                    style: const TextStyle(
                                      color: _textPrimary,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      statusLabel,
                                      style: TextStyle(
                                        color: badgeText,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WithdrawSkeleton extends StatefulWidget {
  const _WithdrawSkeleton();

  @override
  State<_WithdrawSkeleton> createState() => _WithdrawSkeletonState();
}

class _WithdrawSkeletonState extends State<_WithdrawSkeleton>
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
        _box(height: 150, radius: 18),
        const SizedBox(height: 14),
        _box(height: 180, radius: 18),
        const SizedBox(height: 14),
        _box(height: 160, radius: 18),
      ],
    );
  }
}