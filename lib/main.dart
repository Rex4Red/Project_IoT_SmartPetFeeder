import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// --- SETUP NOTIFIKASI GLOBAL (TETAP SAMA) ---
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Inisialisasi Notifikasi
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
  );

  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
     onDidReceiveNotificationResponse: (NotificationResponse notificationResponse) {
        // Handler jika notifikasi diklik
      },
  );

  runApp(const MyApp());
}

// --- PALET WARNA TEMA GELAP BERGRADASI ---
class DarkThemeColors {
  // Gradient Latar Belakang (Biru Gelap ke Ungu Gelap)
  static const Color bgStart = Color(0xFF0F2027);
  static const Color bgEnd = Color(0xFF203A43);
  
  // Warna Permukaan Kartu (Abu Gelap Kebiruan)
  static const Color cardSurface = Color(0xFF1E2746);
  
  // Gradient Aksen Utama (Oranye ke Emas) untuk Tombol
  static const Color primaryAccentStart = Color(0xFFFF512F);
  static const Color primaryAccentEnd = Color(0xFFF09819);
  
  // Teks
  static const Color textLight = Colors.white;
  static const Color textDim = Color(0xFFB2BEC3);
  
  // Status
  static const Color success = Color(0xFF00C853); // Hijau Neon
  static const Color danger = Color(0xFFFF3D00); // Merah Oranye Terang
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    // Mengatur warna status bar HP jadi transparan agar menyatu
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        // Setup Tema Dasar Gelap
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.transparent, // Transparan utk background gradient
        primaryColor: DarkThemeColors.primaryAccentStart,
        useMaterial3: true,
        fontFamily: 'Poppins',
        // Mengatur default warna teks dan input
        textTheme: const TextTheme(
          bodyMedium: TextStyle(color: DarkThemeColors.textLight),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: DarkThemeColors.cardSurface.withOpacity(0.5),
          hintStyle: TextStyle(color: DarkThemeColors.textDim),
          labelStyle: TextStyle(color: DarkThemeColors.textLight),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide(color: DarkThemeColors.textDim.withOpacity(0.3)),
          ),
           focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: const BorderSide(color: DarkThemeColors.primaryAccentStart),
          ),
        )
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  bool isLoading = false;
  bool isAutoMode = false;
  bool isAlertShown = false;
  
  double targetPorsi = 20.0;
  final TextEditingController _thresholdController = TextEditingController(text: "50");

  @override
  void initState() {
    super.initState();
    _requestNotificationPermission();
    _listenToAutoMode();
    _listenToStockStatus();
    _listenToTargetPorsi();
    _listenToAutoThreshold();
  }

  void _requestNotificationPermission() {
    flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  }

  Future<void> _showNotification() async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'channel_stok_habis', 'Peringatan Stok',
      channelDescription: 'Notifikasi saat pakan habis',
      importance: Importance.max, priority: Priority.high,
      color: DarkThemeColors.danger, enableVibration: true, playSound: true,
    );
    const NotificationDetails platformDetails = NotificationDetails(android: androidDetails);
    await flutterLocalNotificationsPlugin.show(
      0, 'PERHATIAN! ⚠️', 'Stok pakan hewan peliharaan HABIS. Mohon isi ulang!', platformDetails,
    );
  }

  // --- LISTENERS FIREBASE (LOGIKA SAMA) ---
  void _listenToAutoMode() {
    _dbRef.child('petfeeder/control/auto_mode').onValue.listen((event) {
      final val = event.snapshot.value;
      if (val != null && mounted) setState(() => isAutoMode = (val == 1));
    });
  }

  void _listenToTargetPorsi() {
    _dbRef.child('petfeeder/control/target').once().then((event) {
      final val = event.snapshot.value;
      if (val != null && mounted) setState(() => targetPorsi = double.parse(val.toString()));
    });
  }
  
  void _listenToAutoThreshold() {
    _dbRef.child('petfeeder/control/auto_threshold').once().then((event) {
      final val = event.snapshot.value;
      if (val != null && mounted) _thresholdController.text = val.toString();
    });
  }

  void _listenToStockStatus() {
    _dbRef.child('petfeeder/status/stok_jarak').onValue.listen((event) {
      final val = event.snapshot.value;
      if (val != null) {
        int jarak = int.parse(val.toString());
        if (jarak > 15 && !isAlertShown) {
          if (mounted) { _showNotification(); setState(() => isAlertShown = true); }
        } else if (jarak <= 15 && isAlertShown) {
          if (mounted) setState(() => isAlertShown = false);
        }
      }
    });
  }

  // --- FUNGSI KONTROL ---
  void _toggleAutoMode(bool value) {
    setState(() => isAutoMode = value);
    _dbRef.child('petfeeder/control').update({'auto_mode': value ? 1 : 0});
  }
  
  void _saveAutoThreshold(String value) {
    if (value.isNotEmpty) {
      int val = int.parse(value);
      _dbRef.child('petfeeder/control').update({'auto_threshold': val});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("Batas Auto disimpan: ${val}g"),
        backgroundColor: DarkThemeColors.primaryAccentStart,
      ));
    }
  }

  void _updateTargetPorsi(double value) { setState(() => targetPorsi = value); }
  void _saveTargetPorsi(double value) { _dbRef.child('petfeeder/control').update({'target': value.toInt()}); }

  void beriMakan() async {
    setState(() => isLoading = true);
    try {
      await _dbRef.child('petfeeder/control').update({'feed': 1, 'target': targetPorsi.toInt()});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Mengirim perintah... 🚀"), 
        backgroundColor: DarkThemeColors.primaryAccentStart
      ));
    } catch (e) {}
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Hapus backgroundColor solid, ganti dengan Container bergradasi
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [DarkThemeColors.bgStart, DarkThemeColors.bgEnd], // Gradasi Latar Belakang
          )
        ),
        child: SafeArea(
          child: StreamBuilder(
            stream: _dbRef.child('petfeeder/status').onValue,
            builder: (context, snapshot) {
              String beratText = "0.0";
              int jarakVal = 0;
              if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
                final data = snapshot.data!.snapshot.value as Map;
                beratText = double.parse(data['berat'].toString()).toStringAsFixed(1);
                jarakVal = int.parse(data['stok_jarak'].toString());
              }
              bool isEmpty = jarakVal > 15;

              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 30),
                      
                      // --- SETTING AUTO MODE (GELAP) ---
                      _buildDarkCard(
                        child: Column(
                          children: [
                            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const Text("Mode Otomatis", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                CupertinoSwitch(
                                  value: isAutoMode, 
                                  activeColor: DarkThemeColors.primaryAccentStart, // Warna Oranye saat ON
                                  trackColor: Colors.grey.shade800, // Warna gelap saat OFF
                                  onChanged: _toggleAutoMode
                                ),
                            ]),
                            const SizedBox(height: 15),
                            Row(
                              children: [
                                Expanded(child: Text("Isi ulang jika berat <", style: TextStyle(color: isAutoMode ? DarkThemeColors.textLight : DarkThemeColors.textDim))),
                                SizedBox(
                                  width: 100,
                                  child: TextField(
                                    controller: _thresholdController,
                                    enabled: isAutoMode,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: DarkThemeColors.textLight, fontWeight: FontWeight.bold), // Teks putih
                                    decoration: const InputDecoration(
                                      suffixText: "g", suffixStyle: TextStyle(color: DarkThemeColors.textDim),
                                      contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                    ),
                                    onSubmitted: _saveAutoThreshold,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      
                      const SizedBox(height: 20),
                      
                      // KARTU STATUS
                      Row(children: [
                          Expanded(child: _buildStatusCard("Berat Pakan", "$beratText g", Icons.scale_rounded, DarkThemeColors.primaryAccentStart, true)),
                          const SizedBox(width: 15),
                          Expanded(child: _buildStatusCard("Sisa Stok", isEmpty ? "Habis!" : "Aman", Icons.inventory_2_rounded, isEmpty ? DarkThemeColors.danger : DarkThemeColors.success, !isEmpty)),
                      ]),

                      const SizedBox(height: 20),

                      // SLIDER PORSI
                      _buildDarkCard(
                        child: Column(
                          children: [
                            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                const Text("Target Porsi Manual", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                Text("${targetPorsi.toInt()} g", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: DarkThemeColors.primaryAccentEnd)),
                            ]),
                            const SizedBox(height: 10),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: DarkThemeColors.primaryAccentStart,
                                inactiveTrackColor: Colors.grey.shade800,
                                thumbColor: DarkThemeColors.primaryAccentEnd,
                                trackHeight: 6.0,
                                overlayColor: DarkThemeColors.primaryAccentStart.withOpacity(0.2)
                              ),
                              child: Slider(value: targetPorsi, min: 10, max: 100, divisions: 18, label: "${targetPorsi.toInt()}g", onChanged: _updateTargetPorsi, onChangeEnd: _saveTargetPorsi),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 30),

                      // TOMBOL UTAMA BERGRADASI
                      Container(
                        width: double.infinity,
                        height: 65,
                        decoration: BoxDecoration(
                          // Membuat gradasi pada container pembungkus tombol
                          gradient: LinearGradient(
                            colors: isLoading || isAutoMode 
                              ? [Colors.grey.shade700, Colors.grey.shade800] // Gradasi abu jika disable
                              : [DarkThemeColors.primaryAccentStart, DarkThemeColors.primaryAccentEnd], // Gradasi Oranye jika aktif
                          ),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(
                              color: (isLoading || isAutoMode ? Colors.transparent : DarkThemeColors.primaryAccentStart).withOpacity(0.4),
                              blurRadius: 20, offset: const Offset(0, 10)
                            )
                          ]
                        ),
                        child: ElevatedButton(
                          onPressed: isLoading || isAutoMode ? null : beriMakan,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent, // Background transparan agar gradasi terlihat
                            shadowColor: Colors.transparent, // Hilangkan shadow bawaan
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))
                          ),
                          child: isLoading 
                            ? const CircularProgressIndicator(color: Colors.white) 
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.restaurant, size: 26),
                                  SizedBox(width: 10),
                                  Text("BERI MAKAN SEKARANG", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                                ],
                              ),
                        ),
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // --- WIDGET HELPER TEMA GELAP ---

  // Widget Header dengan Ikon Profil yang menyala
  Widget _buildHeader() {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text("Selamat Malam, User! 🌙", style: TextStyle(color: DarkThemeColors.textDim, fontSize: 14)),
            const SizedBox(height: 5),
            const Text("Smart Feeder", style: TextStyle(color: DarkThemeColors.textLight, fontWeight: FontWeight.bold, fontSize: 28, letterSpacing: 1)),
        ]),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: DarkThemeColors.cardSurface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: DarkThemeColors.primaryAccentStart.withOpacity(0.3)),
             boxShadow: [BoxShadow(color: DarkThemeColors.primaryAccentStart.withOpacity(0.1), blurRadius: 15)]
          ),
          child: const Icon(Icons.pets_rounded, color: DarkThemeColors.primaryAccentStart, size: 28)
        )
    ]);
  }

  // Helper untuk membuat Kartu Gelap standar
  Widget _buildDarkCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: DarkThemeColors.cardSurface.withOpacity(0.8), // Sedikit transparan
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white.withOpacity(0.05)), // Border tipis
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: child,
    );
  }

  // Helper untuk Status Card (menggunakan _buildDarkCard di dalamnya)
  Widget _buildStatusCard(String title, String value, IconData icon, Color color, bool isHealthy) {
    return _buildDarkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withOpacity(0.15), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 15),
          Text(title, style: const TextStyle(color: DarkThemeColors.textDim, fontSize: 13)),
          const SizedBox(height: 5),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isHealthy ? DarkThemeColors.textLight : DarkThemeColors.danger)),
      ]),
    );
  }
}