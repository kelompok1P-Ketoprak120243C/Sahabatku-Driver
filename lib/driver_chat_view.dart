import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:io';
import 'dart:async'; 
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:video_player/video_player.dart'; 
import 'package:intl/intl.dart'; // <-- PACKAGE BARU UNTUK FORMAT JAM

class DriverChatView extends StatefulWidget {
  final String orderId;
  final String customerName;
  final String tipeLayanan; 

  const DriverChatView({
    super.key,
    required this.orderId,
    required this.customerName,
    this.tipeLayanan = 'ride', 
  });

  @override
  State<DriverChatView> createState() => _DriverChatViewState();
}

class _DriverChatViewState extends State<DriverChatView> {
  final TextEditingController _pesanController = TextEditingController();
  final Color brandBlue = const Color(0xFF0085FF);

  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;
  String _uploadType = ''; 

  Timer? _typingTimer;
  bool _isTypingStatusSent = false;
  bool _showStickerMenu = false; 

  late List<String> _pesanCepat;

  @override
  void initState() {
    super.initState();
    
    if (widget.tipeLayanan == 'send') {
      _pesanCepat = [
        "Halo, mohon fotokan barangnya ya",
        "Penerima atas nama siapa?",
        "Titik jemput sesuai maps kan?",
      ];
    } else if (widget.tipeLayanan == 'food') {
      _pesanCepat = [
        "Halo, pesanannya sesuai aplikasi ya",
        "Mohon ditunggu, lagi ngantre nih",
        "Ada tambahan pesanan lain?",
      ];
    } else {
      _pesanCepat = [
        "Halo, saya sudah di jalan",
        "Titik jemput sesuai maps ya?",
        "Mohon tunggu sebentar ya",
      ];
    }
  }

  void _updateTypingStatus(bool isTyping) async {
    if (_isTypingStatusSent == isTyping) return;
    _isTypingStatusSent = isTyping;

    await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).update({
      'driverTyping': isTyping, 
    });
  }

  void _onTextChanged(String text) {
    if (text.isNotEmpty) {
      _updateTypingStatus(true);
    } else {
      _updateTypingStatus(false);
    }

    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      _updateTypingStatus(false); 
    });
  }

  Future<void> _kirimPesan() async {
    if (_pesanController.text.trim().isEmpty) return;

    String pesan = _pesanController.text;
    _pesanController.clear();
    _updateTypingStatus(false); 

    setState(() => _showStickerMenu = false); 

    await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).collection('chats').add({
      'sender': 'driver',
      'message': pesan,
      'timestamp': FieldValue.serverTimestamp(),
      'isRead': false, // <-- STATUS BELUM DIBACA
    });
  }

  Future<void> _kirimStiker(String urlStiker) async {
    setState(() => _showStickerMenu = false); 
    _updateTypingStatus(false);

    await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).collection('chats').add({
      'sender': 'driver',
      'message': 'Mengirim stiker',
      'stickerUrl': urlStiker, 
      'timestamp': FieldValue.serverTimestamp(),
      'isRead': false, // <-- STATUS BELUM DIBACA
    });
  }

  Future<void> _kirimFotoAtauVideo(bool isVideo) async {
    try {
      XFile? mediaFile;
      
      if (isVideo) {
        mediaFile = await _picker.pickVideo(source: ImageSource.gallery);
      } else {
        mediaFile = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
      }

      if (mediaFile == null) return;

      setState(() {
        _isUploading = true;
        _uploadType = isVideo ? 'video' : 'foto';
        _showStickerMenu = false;
      });

      String fileName = '${DateTime.now().millisecondsSinceEpoch}.${isVideo ? 'mp4' : 'jpg'}';
      String folderName = isVideo ? 'chat_videos' : 'chat_images';

      Reference ref = FirebaseStorage.instance.ref().child(folderName).child(widget.orderId).child(fileName);

      UploadTask uploadTask = ref.putFile(File(mediaFile.path));
      TaskSnapshot snapshot = await uploadTask;
      String downloadUrl = await snapshot.ref.getDownloadURL();

      _updateTypingStatus(false); 

      await FirebaseFirestore.instance.collection('orders').doc(widget.orderId).collection('chats').add({
        'sender': 'driver',
        'message': isVideo ? '🎥 Mengirim video' : '📷 Mengirim foto',
        'imageUrl': isVideo ? null : downloadUrl,
        'videoUrl': isVideo ? downloadUrl : null, 
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false, // <-- STATUS BELUM DIBACA
      });

      setState(() {
        _isUploading = false;
      });
    } catch (e) {
      setState(() {
        _isUploading = false;
      });
      debugPrint("Waduh, gagal ngirim media bos: $e");
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel(); 
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA), 
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.customerName, style: const TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold)),
            Text(
              widget.tipeLayanan == 'send' ? 'Customer Sahabat Send' : 'Customer Sahabat Ride', 
              style: const TextStyle(color: Colors.grey, fontSize: 12)
            ),
          ],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/chat_bg.png'), 
            fit: BoxFit.cover,
            opacity: 0.08, 
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('orders')
                    .doc(widget.orderId)
                    .collection('chats')
                    .orderBy('timestamp', descending: true)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                  var chats = snapshot.data!.docs;

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: chats.length + 1,
                    itemBuilder: (context, index) {
                      if (index == chats.length) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 24, top: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.9), 
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4)]
                          ),
                          child: const Text(
                            'Pesan dan panggilan Anda dilindungi sistem. Jangan berikan informasi pribadi atau password kepada siapapun.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w600),
                          ),
                        );
                      }

                      var data = chats[index].data() as Map<String, dynamic>;

                      bool isMe = data['sender'] == 'driver';
                      bool hasImage = data.containsKey('imageUrl') && data['imageUrl'] != null;
                      bool hasVideo = data.containsKey('videoUrl') && data['videoUrl'] != null;
                      bool hasSticker = data.containsKey('stickerUrl') && data['stickerUrl'] != null;
                      bool isRead = data['isRead'] ?? false; // <-- TARIK STATUS BACA

                      // FORMAT JAM DARI TIMESTAMP
                      Timestamp? tStamp = data['timestamp'] as Timestamp?;
                      String timeString = tStamp != null 
                          ? DateFormat('HH:mm').format(tStamp.toDate()) 
                          : DateFormat('HH:mm').format(DateTime.now());

                      // OTOMATIS BACA PESAN CUSTOMER SAAT LAYAR DIBUKA
                      if (!isMe && !isRead) {
                        chats[index].reference.update({'isRead': true});
                      }

                      Widget messageContent;

                      if (hasSticker) {
                        messageContent = Image.network(data['stickerUrl'], width: 140, height: 140, fit: BoxFit.contain);
                      } else if (hasVideo) {
                        messageContent = GestureDetector(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => FullScreenVideoView(videoUrl: data['videoUrl']))),
                          child: Container(
                            width: 220, height: 280,
                            decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(12)),
                            child: const Center(
                              child: Icon(Icons.play_circle_fill, color: Colors.white, size: 60), 
                            ),
                          ),
                        );
                      } else if (hasImage) {
                        messageContent = GestureDetector(
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => FullScreenImageView(imageUrl: data['imageUrl']))),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(data['imageUrl'], width: 220, height: 280, fit: BoxFit.cover),
                          ),
                        );
                      } else {
                        messageContent = Text(
                          data['message'] ?? '',
                          style: TextStyle(color: isMe ? Colors.white : Colors.black87, fontSize: 15),
                        );
                      }

                      return Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          // Merapikan padding agar jam + ceklis muat di bawah konten
                          padding: hasSticker ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: hasSticker ? null : BoxDecoration(
                            color: isMe ? brandBlue : Colors.white,
                            boxShadow: isMe ? [] : [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))],
                            borderRadius: BorderRadius.circular(16).copyWith(
                              bottomRight: isMe ? const Radius.circular(0) : const Radius.circular(16),
                              bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                            children: [
                              messageContent,
                              if (!hasSticker) const SizedBox(height: 4),
                              
                              // 👇 BARIS UNTUK JAM & CEKLIS BIRU 👇
                              if (!hasSticker)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      timeString,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isMe ? Colors.white.withOpacity(0.8) : Colors.black54,
                                      ),
                                    ),
                                    if (isMe) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        isRead ? Icons.done_all_rounded : Icons.check_rounded,
                                        size: 14,
                                        // Ceklis Cyan Terang agar kontras di latar biru
                                        color: isRead ? Colors.cyanAccent : Colors.white.withOpacity(0.7), 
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

            StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('orders').doc(widget.orderId).snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasData && snapshot.data!.exists) {
                  var orderData = snapshot.data!.data() as Map<String, dynamic>;
                  if (orderData['customerTyping'] == true) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.grey)),
                          const SizedBox(width: 8),
                          Text('${widget.customerName} sedang mengetik...', style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontStyle: FontStyle.italic)),
                        ],
                      ),
                    );
                  }
                }
                return const SizedBox.shrink(); 
              },
            ),

            SizedBox(
              height: 50,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _pesanCepat.length,
                itemBuilder: (context, index) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(_pesanCepat[index], style: const TextStyle(color: Colors.black87, fontSize: 13)),
                      backgroundColor: Colors.white.withOpacity(0.9), 
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      onPressed: () {
                        _pesanController.text = _pesanCepat[index];
                        _kirimPesan();
                      },
                    ),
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
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: brandBlue)),
                    const SizedBox(width: 8),
                    Text("Mengirim $_uploadType...", style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ],
                ),
              ),

            if (_showStickerMenu)
              Container(
                height: 250,
                width: double.infinity,
                decoration: BoxDecoration(color: Colors.grey.shade100, border: Border(top: BorderSide(color: Colors.grey.shade300))),
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('master_stickers').where('role', isEqualTo: 'driver').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const Center(child: Text("Belum ada stiker dari Admin", style: TextStyle(color: Colors.grey)));
                    }

                    return GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4, 
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                      ),
                      itemCount: snapshot.data!.docs.length,
                      itemBuilder: (context, index) {
                        String stikerUrl = snapshot.data!.docs[index]['url'];
                        return GestureDetector(
                          onTap: () => _kirimStiker(stikerUrl), 
                          child: Image.network(stikerUrl, fit: BoxFit.contain),
                        );
                      },
                    );
                  },
                ),
              ),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(_showStickerMenu ? Icons.keyboard_arrow_down : Icons.emoji_emotions_outlined, color: _showStickerMenu ? Colors.grey : brandBlue, size: 28),
                    onPressed: () {
                      FocusScope.of(context).unfocus(); 
                      setState(() => _showStickerMenu = !_showStickerMenu);
                    },
                  ),
                  
                  PopupMenuButton<String>(
                    icon: Icon(Icons.attach_file, color: brandBlue, size: 26),
                    onSelected: (value) {
                      if (value == 'foto') _kirimFotoAtauVideo(false);
                      if (value == 'video') _kirimFotoAtauVideo(true);
                    },
                    itemBuilder: (BuildContext context) => [
                      const PopupMenuItem(value: 'foto', child: Row(children: [Icon(Icons.photo, color: Colors.blue), SizedBox(width: 8), Text('Kirim Foto')])),
                      const PopupMenuItem(value: 'video', child: Row(children: [Icon(Icons.videocam, color: Colors.red), SizedBox(width: 8), Text('Kirim Video')])),
                    ],
                  ),

                  Expanded(
                    child: TextField(
                      controller: _pesanController,
                      onChanged: _onTextChanged, 
                      onTap: () => setState(() => _showStickerMenu = false), 
                      decoration: InputDecoration(
                        hintText: 'Ketik pesan...',
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: brandBlue,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white, size: 20),
                      onPressed: _kirimPesan,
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
}

// ========================================================
// 📸 WIDGET: FULL SCREEN IMAGE
// ========================================================
class FullScreenImageView extends StatelessWidget {
  final String imageUrl;
  const FullScreenImageView({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black, 
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), elevation: 0),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true, minScale: 0.5, maxScale: 4.0, 
          child: Image.network(imageUrl),
        ),
      ),
    );
  }
}

// ========================================================
// 🎥 WIDGET: FULL SCREEN VIDEO PLAYER
// ========================================================
class FullScreenVideoView extends StatefulWidget {
  final String videoUrl;
  const FullScreenVideoView({super.key, required this.videoUrl});

  @override
  State<FullScreenVideoView> createState() => _FullScreenVideoViewState();
}

class _FullScreenVideoViewState extends State<FullScreenVideoView> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        setState(() { _isInitialized = true; });
        _controller.play(); 
      });
  }

  @override
  void dispose() {
    _controller.dispose(); 
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white), elevation: 0),
      body: Center(
        child: _isInitialized
            ? AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    VideoPlayer(_controller),
                    Center(
                      child: IconButton(
                        icon: Icon(
                          _controller.value.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
                          color: Colors.white.withOpacity(0.7),
                          size: 60,
                        ),
                        onPressed: () {
                          setState(() {
                            _controller.value.isPlaying ? _controller.pause() : _controller.play();
                          });
                        },
                      ),
                    ),
                    VideoProgressIndicator(_controller, allowScrubbing: true, colors: const VideoProgressColors(playedColor: Colors.blue)),
                  ],
                ),
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}