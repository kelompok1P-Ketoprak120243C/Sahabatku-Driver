import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart'; 
import 'driver_waiting_view.dart';
import 'package:firebase_storage/firebase_storage.dart';

class DriverVerificationView extends StatefulWidget {
  const DriverVerificationView({super.key});

  @override
  State<DriverVerificationView> createState() => _DriverVerificationViewState();
}

class _DriverVerificationViewState extends State<DriverVerificationView> {
  final Color brandBlue = const Color(0xFF0085FF);

  // Status Langkah (0: Pribadi, 1: Kendaraan & Bank, 2: Dokumen)
  int _currentStep = 0;

  // Penampung teks
  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _nikController = TextEditingController();
  final TextEditingController _platController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _rekeningController = TextEditingController();

  String? _selectedMotor;
  String? _selectedBank;
  bool _isAgreedToTerms = false;

  final ImagePicker _picker = ImagePicker();
  File? _ktpImage;
  File? _simImage;
  File? _stnkImage; 
  bool _isLoading = false; 

  final List<String> _daftarMotor = [
    'Honda Beat', 'Honda Vario 125', 'Honda Vario 150', 'Honda Vario 160', 
    'Honda Scoopy', 'Honda PCX', 'Honda Supra', 'Yamaha NMAX', 'Yamaha Aerox', 
    'Yamaha Lexi', 'Yamaha Mio', 'Yamaha Fazzio', 'Vespa Matic', 'Suzuki Nex', 'Lainnya'
  ];

  final List<String> _daftarBank = [
    'BCA', 'Mandiri', 'BRI', 'BNI', 'BSI', 'Bank Jago', 'SeaBank', 
    'GoPay', 'DANA', 'OVO', 'ShopeePay', 'LinkAja'
  ];

  Future<void> _bukaKamera(String tipeDokumen) async {
    final XFile? photo = await _picker.pickImage(source: ImageSource.camera, imageQuality: 50);
    
    if (photo != null) {
      setState(() {
        if (tipeDokumen == 'ktp') {
          _ktpImage = File(photo.path);
        } else if (tipeDokumen == 'sim') {
          _simImage = File(photo.path);
        } else if (tipeDokumen == 'stnk') {
          _stnkImage = File(photo.path);
        }
      });
    }
  }

  void _tampilkanPilihanBottomSheet(String title, List<String> items, Function(String) onSelect) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.65,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(margin: const EdgeInsets.symmetric(vertical: 12), height: 5, width: 40, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
              Text('Pilih $title', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (context, index) => Divider(height: 1, color: Colors.grey.shade100),
                  itemBuilder: (context, index) {
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                      title: Text(items[index], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: brandBlue.withOpacity(0.5)),
                      onTap: () {
                        onSelect(items[index]);
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // LOGIKA VALIDASI PER LANGKAH
  void _lanjutKeLangkahBerikutnya() {
    if (_currentStep == 0) {
      if (_namaController.text.isEmpty || _phoneController.text.isEmpty || _nikController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lengkapi data pribadi terlebih dahulu.'), backgroundColor: Colors.red));
        return;
      }
      if (_nikController.text.length != 16) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('NIK wajib 16 digit angka.'), backgroundColor: Colors.orange));
        return;
      }
    } else if (_currentStep == 1) {
      if (_selectedMotor == null || _platController.text.isEmpty || _selectedBank == null || _rekeningController.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lengkapi data kendaraan dan finansial terlebih dahulu.'), backgroundColor: Colors.red));
        return;
      }
    }
    
    // Lanjut ke step berikutnya
    setState(() {
      _currentStep++;
    });
  }

  void _kembaliKeLangkahSebelumnya() {
    if (_currentStep > 0) {
      setState(() {
        _currentStep--;
      });
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _kirimDataKePusat() async {
    if (_ktpImage == null || _simImage == null || _stnkImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pastikan ketiga dokumen wajib telah difoto.'), backgroundColor: Colors.red));
      return;
    }

    if (!_isAgreedToTerms) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Anda harus menyetujui Syarat & Ketentuan terlebih dahulu.'), backgroundColor: Colors.red));
      return;
    }

    setState(() { _isLoading = true; });

    try {
      String inputNomorHp = _phoneController.text.trim();

      var cekAktif = await FirebaseFirestore.instance.collection('active_drivers').where('phone', isEqualTo: inputNomorHp).get();
      var cekPending = await FirebaseFirestore.instance.collection('pending_drivers').where('phone', isEqualTo: inputNomorHp).get();

      if (cekAktif.docs.isNotEmpty || cekPending.docs.isNotEmpty) {
        setState(() { _isLoading = false; }); 
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pendaftaran ditolak: Nomor HP telah terdaftar.'), backgroundColor: Colors.red, duration: Duration(seconds: 4))
          );
        }
        return; 
      }

      String timeStamp = DateTime.now().millisecondsSinceEpoch.toString();
      
      Future<String> uploadFoto(File file, String namaFile) async {
        final storageRef = FirebaseStorage.instance.ref().child('berkas_driver/$timeStamp/$namaFile.jpg');
        await storageRef.putFile(file);
        return await storageRef.getDownloadURL();
      }

      List<String> urls = await Future.wait([
        uploadFoto(_ktpImage!, 'ktp'),
        uploadFoto(_simImage!, 'sim'),
        uploadFoto(_stnkImage!, 'stnk'),
      ]);

      DocumentReference docRef = await FirebaseFirestore.instance.collection('pending_drivers').add({
        'name': _namaController.text.trim(),
        'phone': inputNomorHp, 
        'nik': _nikController.text.trim(),
        'motor': _selectedMotor, 
        'plat': _platController.text.trim().toUpperCase(), 
        'nama_bank': _selectedBank, 
        'rekening_pencairan': _rekeningController.text.trim(),
        'status': 'Menunggu Review',
        'created_at': FieldValue.serverTimestamp(), 
        'foto_ktp': urls[0],
        'foto_sim': urls[1],
        'foto_stnk': urls[2],
        'foto_wajah': '', 
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verifikasi Terkirim!'), backgroundColor: Colors.green));
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => DriverWaitingView(docId: docRef.id)));
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Terjadi kesalahan: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() { _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _kembaliKeLangkahSebelumnya();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87, size: 20),
            onPressed: _kembaliKeLangkahSebelumnya,
          ),
          title: const Text('Pendaftaran Mitra', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 16)),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: Row(
              children: [
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 300), height: 3, color: _currentStep >= 0 ? brandBlue : Colors.grey.shade200)),
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 300), height: 3, color: _currentStep >= 1 ? brandBlue : Colors.grey.shade200)),
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 300), height: 3, color: _currentStep >= 2 ? brandBlue : Colors.grey.shade200)),
              ],
            ),
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _buildCurrentStepContent(),
                  ),
                ),
              ),
              
              // ==========================================
              // BAGIAN BAWAH: TOMBOL NAVIGASI
              // ==========================================
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.grey.shade200)),
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: double.infinity, height: 52,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: (_isLoading || (_currentStep == 2 && !_isAgreedToTerms)) ? Colors.grey.shade400 : brandBlue,
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent, shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: (_isLoading || (_currentStep == 2 && !_isAgreedToTerms)) 
                        ? null 
                        : (_currentStep == 2 ? _kirimDataKePusat : _lanjutKeLangkahBerikutnya),
                    child: _isLoading 
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5)) 
                        : Text(
                            _currentStep == 2 ? 'Kirim Data Verifikasi' : 'Lanjut', 
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)
                          ),
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================
  // LOGIKA PEMBAGIAN KONTEN HALAMAN BERDASARKAN LANGKAH (STEP)
  // =========================================================
  Widget _buildCurrentStepContent() {
    if (_currentStep == 0) {
      return _buildStep1DataPribadi(key: const ValueKey(0));
    } else if (_currentStep == 1) {
      return _buildStep2DataKendaraan(key: const ValueKey(1));
    } else {
      return _buildStep3Dokumen(key: const ValueKey(2));
    }
  }

  // --- STEP 1: DATA PRIBADI ---
  Widget _buildStep1DataPribadi({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Data Pribadi', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.black87)),
        const SizedBox(height: 8),
        const Text('Pastikan nama dan NIK yang Anda masukkan sesuai dengan Kartu Tanda Penduduk (KTP) asli.', style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.4)),
        const SizedBox(height: 32),
        _buildModernTextField(label: 'Nama Lengkap (Sesuai KTP)', icon: Icons.person_rounded, controller: _namaController, textCapitalization: TextCapitalization.words),
        const SizedBox(height: 16),
        _buildModernTextField(label: 'Nomor HP Aktif (Awali dengan 08)', icon: Icons.phone_iphone_rounded, isNumber: true, controller: _phoneController, maxLength: 15),
        const SizedBox(height: 16),
        _buildModernTextField(label: 'Nomor Induk Kependudukan (NIK)', icon: Icons.badge_rounded, isNumber: true, controller: _nikController, maxLength: 16),
      ],
    );
  }

  // --- STEP 2: KENDARAAN & BANK ---
  Widget _buildStep2DataKendaraan({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Kendaraan & Finansial', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.black87)),
        const SizedBox(height: 8),
        const Text('Masukkan detail kendaraan untuk operasional dan nomor rekening yang valid untuk pencairan pendapatan.', style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.4)),
        const SizedBox(height: 32),
        _buildSelectorBox(
          label: 'Merk & Tipe Motor', 
          icon: Icons.motorcycle_rounded, 
          value: _selectedMotor, 
          onTap: () => _tampilkanPilihanBottomSheet('Merk Motor', _daftarMotor, (val) => setState(() => _selectedMotor = val))
        ),
        const SizedBox(height: 16),
        _buildModernTextField(label: 'Plat Nomor Kendaraan (Cth: E 5575 PAW)', icon: Icons.pin_rounded, controller: _platController, textCapitalization: TextCapitalization.characters, maxLength: 11),
        const SizedBox(height: 16),
        _buildSelectorBox(
          label: 'Nama Bank / E-Wallet', 
          icon: Icons.account_balance_wallet_rounded, 
          value: _selectedBank, 
          onTap: () => _tampilkanPilihanBottomSheet('Bank Pencairan', _daftarBank, (val) => setState(() => _selectedBank = val))
        ),
        const SizedBox(height: 16),
        _buildModernTextField(label: 'Nomor Rekening / HP E-Wallet', icon: Icons.numbers_rounded, isNumber: true, controller: _rekeningController, maxLength: 20),
      ],
    );
  }

  // --- STEP 3: DOKUMEN & S&K ---
  Widget _buildStep3Dokumen({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Dokumen Wajib', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.black87)),
        const SizedBox(height: 8),
        const Text('Mohon foto dokumen di bawah ini dengan pencahayaan yang terang, teks terbaca jelas, dan tidak terpotong pinggirnya.', style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.4)),
        const SizedBox(height: 32),
        _buildModernUploadBox(title: 'Foto KTP Asli', imageFile: _ktpImage, onTap: () => _bukaKamera('ktp')),
        const SizedBox(height: 14),
        _buildModernUploadBox(title: 'Foto SIM C Aktif', imageFile: _simImage, onTap: () => _bukaKamera('sim')),
        const SizedBox(height: 14),
        _buildModernUploadBox(title: 'Foto STNK Aktif', imageFile: _stnkImage, onTap: () => _bukaKamera('stnk')),
        const SizedBox(height: 48),

        // CHECKBOX SYARAT & KETENTUAN
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: brandBlue.withOpacity(0.05), borderRadius: BorderRadius.circular(12), border: Border.all(color: brandBlue.withOpacity(0.2))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24, height: 24,
                child: Checkbox(
                  value: _isAgreedToTerms,
                  activeColor: brandBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  onChanged: (val) {
                    setState(() => _isAgreedToTerms = val ?? false);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Saya menyatakan bahwa data di atas adalah benar, dan saya menyetujui ',
                    style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.5),
                    children: [
                      TextSpan(
                        text: 'Syarat & Ketentuan',
                        style: TextStyle(color: brandBlue, fontWeight: FontWeight.bold),
                      ),
                      const TextSpan(text: ' yang berlaku sebagai Mitra Pengemudi Sahabatku.'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================
  // KOMPONEN DESAIN UI BAWAHAN
  // =========================================================

  Widget _buildSelectorBox({required String label, required IconData icon, required String? value, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Icon(icon, color: Colors.grey.shade600, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                value ?? label, 
                style: TextStyle(
                  fontWeight: value == null ? FontWeight.normal : FontWeight.w600, 
                  color: value == null ? Colors.black54 : Colors.black87,
                  fontSize: 15
                )
              ),
            ),
            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.black38),
          ],
        ),
      ),
    );
  }

  Widget _buildModernTextField({
    required String label, 
    required IconData icon, 
    bool isNumber = false, 
    required TextEditingController controller, 
    TextCapitalization textCapitalization = TextCapitalization.none,
    int? maxLength,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: TextField(
        controller: controller,
        keyboardType: isNumber ? TextInputType.number : TextInputType.text,
        textCapitalization: textCapitalization,
        maxLength: maxLength,
        style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.black87),
        decoration: InputDecoration(
          labelText: label,
          counterText: '', 
          labelStyle: const TextStyle(color: Colors.black54, fontSize: 14),
          prefixIcon: Icon(icon, color: Colors.grey.shade600, size: 22),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        ),
      ),
    );
  }

  Widget _buildModernUploadBox({required String title, File? imageFile, required VoidCallback onTap}) {
    bool isUploaded = imageFile != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: isUploaded ? Colors.green.withOpacity(0.08) : Colors.white,
          border: Border.all(color: isUploaded ? Colors.green : Colors.grey.shade300, width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: isUploaded ? Colors.green : Colors.grey.shade100, shape: BoxShape.circle),
              child: Icon(isUploaded ? Icons.check_rounded : Icons.camera_alt_rounded, color: isUploaded ? Colors.white : Colors.black54, size: 20),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(isUploaded ? '$title (Tersimpan)' : 'Ambil $title', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: isUploaded ? Colors.green.shade700 : Colors.black87))),
            if (!isUploaded) const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.black38),
          ],
        ),
      ),
    );
  }
}