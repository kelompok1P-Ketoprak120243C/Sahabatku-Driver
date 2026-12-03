import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import 'config/app_secrets.dart';

class ChatCSView extends StatefulWidget {
  final String driverId;
  final String? userName;
  final String userRole;
  final String kategori;

  const ChatCSView({
    super.key,
    required this.driverId,
    this.userName,
    this.userRole = 'driver',
    this.kategori = 'Bantuan Operasional',
  });

  @override
  State<ChatCSView> createState() => _ChatCSViewState();
}

class _ChatCSViewState extends State<ChatCSView> {
  final TextEditingController _pesanController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final Color brandBlue = const Color(0xFF0085FF);

  bool _isUploading = false;
  bool _isAiTyping = false;
  String _resolvedName = 'Mitra Sahabatku';

  @override
  void initState() {
    super.initState();
    _tarikIdentitasUser();
  }

  Future<void> _tarikIdentitasUser() async {
    if (widget.userName != null && widget.userName!.isNotEmpty) {
      setState(() => _resolvedName = widget.userName!);
      return;
    }

    try {
      var db = FirebaseFirestore.instance;
      var docAktif = await db.collection('active_drivers').doc(widget.driverId).get();
      if (docAktif.exists) {
        setState(() => _resolvedName = docAktif.data()?['name'] ?? 'Mitra Driver');
        return;
      }

      var docPending = await db.collection('pending_drivers').doc(widget.driverId).get();
      if (docPending.exists) {
        setState(() => _resolvedName = docPending.data()?['name'] ?? 'Calon Mitra');
        return;
      }

      var docCust = await db.collection('customers').doc(widget.driverId).get();
      if (docCust.exists) {
        setState(() => _resolvedName = docCust.data()?['nama'] ?? 'Pelanggan');
      }
    } catch (_) {}
  }

  // ==========================================
  // 🧠 FUNGSI OTAK MIMIN (GEMINI 2.5 FLASH)
  // ==========================================
  Future<void> _panggilAIGemini(String pesanDriver, {File? imageFile}) async {
    const apiKey = AppSecrets.geminiApiKey;
    // ✅ Perbaikan: Hanya berhenti jika apiKey benar-benar kosong
    if (apiKey.trim().isEmpty) return;

    if (mounted) setState(() => _isAiTyping = true);

    try {
      // 1. Tarik Riwayat Chat dari Firestore (Maks 6 pesan terakhir)
      var historySnap = await FirebaseFirestore.instance
          .collection('cs_chats')
          .doc(widget.driverId)
          .collection('messages')
          .orderBy('timestamp', descending: true)
          .limit(6)
          .get();

      String riwayatTeks = "";
      for (var doc in historySnap.docs.reversed) {
        var d = doc.data();
        String pengirim = (d['sender'] == 'driver' || d['sender'] == 'customer') ? 'User' : 'Mimin';
        String teks = (d['text'] ?? '').toString();

        // Abaikan pesan fallback sistem lama agar AI tidak ikut-ikutan menjawab seperti sistem error
        if (teks.isNotEmpty &&
            teks != '📷 Mengirim lampiran gambar' &&
            !teks.contains('antrean prioritas')) {
          riwayatTeks += "$pengirim: $teks\n";
        }
      }

      // 2. Siapkan Prompt SOP Mimin
      String promptLengkap = '''
Kamu adalah "Mimin", asisten virtual Customer Service resmi dari aplikasi superapp "Sahabatku Delivery" di Jatibarang, Indramayu.
Gaya bahasamu ramah, sopan, dan solutif. Panggil pengguna dengan sebutan "Kak $_resolvedName" atau "Kak".

[SOP BANTUAN SAHABATKU DELIVERY]
1. PENDAFTARAN LAMA: "Mohon ditunggu ya Kak, berkas KTP, SIM, dan STNK Kakak sedang diperiksa oleh tim pusat. Jika dokumen jelas, akun akan otomatis aktif."
2. AKUN BEKU/SUSPEND: "Mohon maaf atas ketidaknyamanannya Kak. Akun Kakak sedang ditangguhkan. Mimin bantu teruskan ke tim pusat ya. [ESKALASI_CS]"
3. RESTORAN TUTUP: "Sayang banget restorannya tutup ya Kak. Silakan batalkan pesanan dengan alasan 'Restoran Tutup' dan hubungi pelanggan ya."
4. KENDALA KENDARAAN / BAN BOCOR: "Utamakan keselamatan Kakak dulu ya! Segera beri tahu pelanggan dan Mimin akan sambungkan ke tim operasional. [ESKALASI_CS]"
5. GANTI PLAT MOTOR / GANTI KENDARAAN: "Untuk perubahan data motor atau plat nomor, Kakak bisa datang langsung ke kantor operasional Sahabatku Delivery di Jatibarang dengan membawa KTP dan STNK asli ya Kak."
6. MINTA ADMIN / KOMPLAIN BERAT: Jika pengguna marah, minta admin, atau lapor error aplikasi: "Baik Kak, Mimin alihkan percakapan ini ke Agen CS Resmi kami ya. [ESKALASI_CS]"

[ATURAN KETAT]
- Jawab maksimal 2-3 kalimat saja.
- WAJIB sertakan kode [ESKALASI_CS] di akhir kalimat HANYA JIKA butuh penanganan manusia.
- Jika pengguna melampirkan gambar, berikan respons empati yang mendeskripsikan gambar tersebut.

[RIWAYAT OBROLAN SEBELUMNYA]
$riwayatTeks

Berdasarkan pedoman dan riwayat di atas, balas pesan terbaru dari User berikut ini:
User: $pesanDriver
Mimin:
''';

      // 3. Inisialisasi Model Gemini 2.5 Flash
      final model = GenerativeModel(
        model: 'gemini-2.5-flash',
        apiKey: apiKey,
        safetySettings: [
          SafetySetting(HarmCategory.harassment, HarmBlockThreshold.none),
          SafetySetting(HarmCategory.hateSpeech, HarmBlockThreshold.none),
          SafetySetting(HarmCategory.sexuallyExplicit, HarmBlockThreshold.none),
          SafetySetting(HarmCategory.dangerousContent, HarmBlockThreshold.none),
        ],
      );

      List<Part> promptParts = [TextPart(promptLengkap)];

      if (imageFile != null) {
        final imageBytes = await imageFile.readAsBytes();
        promptParts.add(DataPart('image/jpeg', imageBytes));
      }

      // 4. Tembak API Gemini
      final response = await model.generateContent([Content.multi(promptParts)]);
      String rawBalasan = response.text ?? '';

      // 5. Cek Eskalasi CS
      bool butuhManusia = rawBalasan.contains('[ESKALASI_CS]') || imageFile != null;
      String balasanBersih = rawBalasan.replaceAll('[ESKALASI_CS]', '').trim();

      if (balasanBersih.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('cs_chats')
            .doc(widget.driverId)
            .collection('messages')
            .add({
          'sender': 'admin',
          'sender_name': 'Mimin AI (Gemini) ✨',
          'text': balasanBersih,
          'timestamp': FieldValue.serverTimestamp(),
          'isRead': false,
        });

        await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
          'user_name': _resolvedName,
          'user_role': widget.userRole,
          'kategori': widget.kategori,
          'last_message': '✨ Mimin: $balasanBersih',
          'last_updated': FieldValue.serverTimestamp(),
          'is_ai_active': !butuhManusia,
          'unread_by_admin': butuhManusia,
          'status': butuhManusia ? 'open' : 'bot_active',
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint("🚨 Error Gemini AI: $e");
      String pesanFallback =
          "Pesan Kakak sudah masuk ke antrean prioritas. Agen CS Sahabatku akan segera membalas pesan Kakak ya.\n(Ketik: $e)";

      await FirebaseFirestore.instance
          .collection('cs_chats')
          .doc(widget.driverId)
          .collection('messages')
          .add({
        'sender': 'admin',
        'sender_name': 'Sistem Sahabatku',
        'text': pesanFallback,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
        'user_name': _resolvedName,
        'user_role': widget.userRole,
        'kategori': widget.kategori,
        'last_message': pesanFallback,
        'last_updated': FieldValue.serverTimestamp(),
        'unread_by_admin': true,
        'is_ai_active': false,
        'status': 'open',
      }, SetOptions(merge: true));
    } finally {
      if (mounted) setState(() => _isAiTyping = false);
    }
  }

  // ==========================================
  // FUNGSI KIRIM TEKS
  // ==========================================
  Future<void> _kirimPesan() async {
    if (_pesanController.text.trim().isEmpty) return;

    String teks = _pesanController.text.trim();
    _pesanController.clear();

    try {
      DocumentSnapshot chatDoc = await FirebaseFirestore.instance
          .collection('cs_chats')
          .doc(widget.driverId)
          .get();

      bool isAiActive = true;
      String currentStatus = 'bot_active';

      if (chatDoc.exists && chatDoc.data() != null) {
        var data = chatDoc.data() as Map<String, dynamic>;
        if (data['status'] == 'closed') {
          isAiActive = true;
          currentStatus = 'bot_active';
        } else {
          isAiActive = data['is_ai_active'] ?? true;
          currentStatus = isAiActive ? 'bot_active' : 'in_progress';
        }
      }

      await FirebaseFirestore.instance
          .collection('cs_chats')
          .doc(widget.driverId)
          .collection('messages')
          .add({
        'sender': 'driver',
        'text': teks,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
        'user_name': _resolvedName,
        'user_role': widget.userRole,
        'kategori': widget.kategori,
        'last_message': teks,
        'last_updated': FieldValue.serverTimestamp(),
        'unread_by_admin': true,
        'is_ai_active': isAiActive,
        'status': currentStatus,
      }, SetOptions(merge: true));

      if (isAiActive) {
        _panggilAIGemini(teks);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengirim pesan')),
        );
      }
    }
  }

  // ==========================================
  // FUNGSI KIRIM GAMBAR
  // ==========================================
  Future<void> _kirimGambar() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (image == null) return;

    setState(() => _isUploading = true);

    try {
      String timeStamp = DateTime.now().millisecondsSinceEpoch.toString();
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('berkas_driver/cs_${widget.driverId}_$timeStamp.jpg');

      await storageRef.putFile(File(image.path));
      String imageUrl = await storageRef.getDownloadURL();

      await FirebaseFirestore.instance
          .collection('cs_chats')
          .doc(widget.driverId)
          .collection('messages')
          .add({
        'sender': 'driver',
        'text': '📷 Mengirim lampiran gambar',
        'imageUrl': imageUrl,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
      });

      await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
        'user_name': _resolvedName,
        'user_role': widget.userRole,
        'kategori': widget.kategori,
        'last_message': '📷 Lampiran Gambar',
        'last_updated': FieldValue.serverTimestamp(),
        'unread_by_admin': true,
        'is_ai_active': false,
        'status': 'open',
      }, SetOptions(merge: true));

      _panggilAIGemini("Tolong bantu cek gambar kendala ini ya Mimin.", imageFile: File(image.path));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengirim gambar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _mintaCSManusiaManual() async {
    await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
      'user_name': _resolvedName,
      'user_role': widget.userRole,
      'kategori': widget.kategori,
      'is_ai_active': false,
      'unread_by_admin': true,
      'status': 'open',
      'last_updated': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await FirebaseFirestore.instance
        .collection('cs_chats')
        .doc(widget.driverId)
        .collection('messages')
        .add({
      'sender': 'admin',
      'sender_name': 'Sistem Sahabatku',
      'text': '🔄 Percakapan telah dialihkan ke Agen CS Manusia. Mohon tunggu, tim kami akan segera membalas pesan Kakak.',
      'timestamp': FieldValue.serverTimestamp(),
      'isRead': false,
    });
  }

  // Fungsi mengaktifkan kembali Mimin AI langsung dari HP jika dibutuhkan
  Future<void> _aktifkanKembaliAI() async {
    await FirebaseFirestore.instance.collection('cs_chats').doc(widget.driverId).set({
      'is_ai_active': true,
      'status': 'bot_active',
      'last_updated': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('cs_chats')
              .doc(widget.driverId)
              .snapshots(),
          builder: (context, snap) {
            bool isAi = true;
            if (snap.hasData && snap.data!.exists) {
              var d = snap.data!.data() as Map<String, dynamic>;
              isAi = d['is_ai_active'] ?? true;
            }
            return Row(
              children: [
                CircleAvatar(
                  backgroundColor: isAi ? brandBlue.withOpacity(0.12) : Colors.green.withOpacity(0.15),
                  radius: 19,
                  child: Icon(
                    isAi ? Icons.auto_awesome : Icons.support_agent_rounded,
                    color: isAi ? brandBlue : Colors.green.shade700,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAi ? 'Mimin AI (Gemini Vision)' : 'Agen CS Sahabatku',
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isAi ? 'Online 24 Jam • Analisis Gambar Aktif' : 'Ditangani Tim Pusat',
                        style: TextStyle(
                          color: isAi ? brandBlue : Colors.green.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isAi)
                  TextButton(
                    onPressed: _mintaCSManusiaManual,
                    child: Text(
                      'Panggil Admin',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: brandBlue),
                    ),
                  )
                else
                  TextButton(
                    onPressed: _aktifkanKembaliAI,
                    child: const Text(
                      'Gunakan AI',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.green),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('cs_chats')
                  .doc(widget.driverId)
                  .collection('messages')
                  .orderBy('timestamp', descending: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                var docs = snapshot.data!.docs;

                if (docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.support_agent_rounded, size: 56, color: Colors.grey.shade300),
                          const SizedBox(height: 12),
                          const Text(
                            'Halo! Ada yang bisa Mimin bantu?',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Kirimkan foto bukti error aplikasi atau kendala orderan. Mimin AI bisa menganalisis gambarmu secara otomatis!',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    var doc = docs[index];
                    var msgData = doc.data() as Map<String, dynamic>;

                    bool isMe = msgData['sender'] == 'driver' || msgData['sender'] == 'customer';
                    String? imageUrl = msgData['imageUrl'];
                    String isiPesan = (msgData['text'] ?? msgData['message'] ?? '').toString();
                    String senderLabel = (msgData['sender_name'] ?? '').toString();
                    bool isRead = msgData['isRead'] ?? false;

                    if (!isMe && !isRead) {
                      doc.reference.update({'isRead': true});
                    }

                    Timestamp? ts = msgData['timestamp'] as Timestamp?;
                    String waktuChat = ts != null
                        ? DateFormat('HH:mm').format(ts.toDate())
                        : DateFormat('HH:mm').format(DateTime.now());

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isMe ? brandBlue : Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
                            bottomRight: isMe ? Radius.zero : const Radius.circular(16),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            )
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                          children: [
                            if (!isMe && senderLabel.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  senderLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: brandBlue,
                                  ),
                                ),
                              ),
                            if (imageUrl != null && imageUrl.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8.0),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(imageUrl, fit: BoxFit.cover),
                                ),
                              ),
                            if (isiPesan.isNotEmpty && isiPesan != '📷 Mengirim lampiran gambar')
                              Text(
                                isiPesan,
                                style: TextStyle(
                                  color: isMe ? Colors.white : Colors.black87,
                                  fontSize: 14,
                                  height: 1.35,
                                ),
                              ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  waktuChat,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isMe ? Colors.white70 : Colors.grey.shade500,
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    isRead ? Icons.done_all_rounded : Icons.check_rounded,
                                    size: 14,
                                    color: isRead ? Colors.cyanAccent : Colors.white70,
                                  ),
                                ]
                              ],
                            )
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_isUploading)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: brandBlue),
                  ),
                  const SizedBox(width: 8),
                  const Text("Mengunggah gambar...", style: TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          if (_isAiTyping)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: brandBlue),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    "Mimin AI sedang mengetik balasan...",
                    style: TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -2))
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(color: brandBlue.withOpacity(0.1), shape: BoxShape.circle),
                    child: IconButton(
                      icon: Icon(Icons.image_rounded, color: brandBlue),
                      onPressed: _isUploading ? null : _kirimGambar,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _pesanController,
                      decoration: InputDecoration(
                        hintText: 'Tulis pesan atau keluhanmu...',
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _kirimPesan(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(color: brandBlue, shape: BoxShape.circle),
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      onPressed: _kirimPesan,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}