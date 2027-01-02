import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:battery_plus/battery_plus.dart';
import 'package:torch_light/torch_light.dart';
import 'package:vibration/vibration.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';

void main() {
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'J.A.R.V.I.S.',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0E17),
        primaryColor: const Color(0xFF00E5FF),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00E5FF),
          secondary: Color(0xFF00B8D4),
        ),
      ),
      home: const JarvisHome(),
    );
  }
}

class ChatMessage {
  final String text;
  final bool isUser;
  final String? imageUrl;
  ChatMessage({required this.text, required this.isUser, this.imageUrl});
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome> {
  final String apiKey = const String.fromEnvironment('GEMINI_API_KEY');



  late final String apiUrl =
      "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=$apiKey";

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  final List<dynamic> _history = [];

  final FlutterTts _tts = FlutterTts();
  final stt.SpeechToText _speech = stt.SpeechToText();
  final Battery _battery = Battery();

  bool _isLoading = false;
  bool _isListening = false;
  bool _torchOn = false;
  String _lastReply = "";
  List<String> _memory = [];

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadMemory();
    _addMessage("Salom! Men J.A.R.V.I.S. — qanday yordam bera olaman?", false);
  }

  Future<void> _initTts() async {
    await _tts.setLanguage("tr-TR");
    await _tts.setSpeechRate(0.5);
  }

  Future<void> _loadMemory() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _memory = prefs.getStringList('jarvis_memory') ?? [];
    });
  }

  Future<void> _saveMemory(String fact) async {
    final prefs = await SharedPreferences.getInstance();
    _memory.add(fact);
    await prefs.setStringList('jarvis_memory', _memory);
    _addMessage("🧠 Eslab qoldim: $fact", false);
  }

  void _addMessage(String text, bool isUser, {String? imageUrl}) {
    setState(() {
      _messages.add(ChatMessage(text: text, isUser: isUser, imageUrl: imageUrl));
    });
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _speak(String text) async {
    if (text.length > 250) text = text.substring(0, 250);
    await _tts.speak(text);
  }

  Future<void> _listen() async {
    if (!_isListening) {
      bool available = await _speech.initialize();
      if (available) {
        setState(() => _isListening = true);
        _speech.listen(onResult: (val) {
          setState(() {
            _controller.text = val.recognizedWords;
          });
        });
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
      if (_controller.text.trim().isNotEmpty) {
        _handleCommand(_controller.text.trim());
      }
    }
  }

  Future<void> _handleCommand(String input) async {
    _controller.clear();
    _addMessage(input, true);
    final cmd = input.toLowerCase();

    if (cmd.startsWith("eslab qol ")) {
      await _saveMemory(input.substring(10).trim());
      return;
    }

    if (cmd.contains("batareya") || cmd.contains("zaryad")) {
      final level = await _battery.batteryLevel;
      final state = await _battery.batteryState;
      final msg = "🔋 Batareya quvvati: $level% (${state.name})";
      _addMessage(msg, false);
      _speak(msg);
      return;
    }

    if (cmd.contains("fonar") || cmd.contains("chiroq")) {
      try {
        if (cmd.contains("off") || cmd.contains("o'chir") || cmd.contains("ochir")) {
          await TorchLight.disableTorch();
          _torchOn = false;
          _addMessage("🔦 Fonar o'chirildi.", false);
        } else {
          await TorchLight.enableTorch();
          _torchOn = true;
          _addMessage("🔦 Fonar yoqildi.", false);
        }
      } catch (e) {
        _addMessage("❌ Fonar xatosi: $e", false);
      }
      return;
    }

    if (cmd.contains("tebrat") || cmd.contains("vibrat")) {
      if (await Vibration.hasVibrator() ?? false) {
        Vibration.vibrate(duration: 500);
        _addMessage("📳 Telefon tebratildi!", false);
      } else {
        _addMessage("Bu qurilmada vibratsiya mavjud emas.", false);
      }
      return;
    }

    if (cmd.startsWith("ob-havo") || cmd.startsWith("obhavo")) {
      final parts = input.split(" ");
      final city = parts.length > 1 ? parts.sublist(1).join(" ") : "Khodjaobad";
      _addMessage("🌤 $city ob-havosi olinmoqda...", false);
      try {
        final res = await http.get(Uri.parse("https://wttr.in/${Uri.encodeComponent(city)}?format=3"));
        if (res.statusCode == 200) {
          _addMessage("🌤 ${res.body.trim()}", false);
          _speak(res.body.trim());
        } else {
          _addMessage("❌ Ob-havo ma'lumoti olinmadi.", false);
        }
      } catch (e) {
        _addMessage("❌ Internet xatosi: $e", false);
      }
      return;
    }

    if (cmd == "pdf") {
      await _createPdf(_lastReply);
      return;
    }

    if (cmd.startsWith("rasm ")) {
      final prompt = input.substring(5).trim();
      final engPrompt = await _translateToEnglish(prompt);
      final url =
          "https://image.pollinations.ai/prompt/${Uri.encodeComponent(engPrompt)}?width=1024&height=1024&nologo=true";
      _addMessage("🎨 Mana siz so'ragan rasm:", false, imageUrl: url);
      return;
    }

    if (cmd == "tozala") {
      setState(() {
        _messages.clear();
        _history.clear();
      });
      _addMessage("Suhbat tozalandi.", false);
      return;
    }

    await _askGemini(input);
  }

  Future<String> _translateToEnglish(String text) async {
    try {
      final res = await http.post(
        Uri.parse(apiUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {"text": "Translate this image prompt to concise English. Output ONLY the English prompt: $text"}
              ]
            }
          ]
        }),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        return data["candidates"][0]["content"]["parts"][0]["text"].toString().trim();
      }
    } catch (_) {}
    return text;
  }

  Future<void> _askGemini(String text) async {
    setState(() => _isLoading = true);
    _history.add({
      "role": "user",
      "parts": [
        {"text": text}
      ]
    });

    final memText = _memory.isNotEmpty ? "\nXotiradagi faktlar: ${_memory.join('; ')}" : "";
    final systemPrompt =
        "Sen Jarvis — Umaralining shaxsiy, aqlli AI yordamchisisan. Har doim qisqa, aniq va foydali javob ber.$memText";

    try {
      final res = await http.post(
        Uri.parse(apiUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "system_instruction": {
            "parts": [
              {"text": systemPrompt}
            ]
          },
          "contents": _history,
        }),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final reply = data["candidates"][0]["content"]["parts"][0]["text"].toString();
        _history.add({
          "role": "model",
          "parts": [
            {"text": reply}
          ]
        });
        _lastReply = reply;
        _addMessage(reply, false);
        _speak(reply);
      } else {
        _history.removeLast();
        _addMessage("❌ Xato (${res.statusCode}): ${res.body}", false);
      }
    } catch (e) {
      _history.removeLast();
      _addMessage("❌ Internet xatosi: $e", false);
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _createPdf(String text) async {
    if (text.isEmpty) {
      _addMessage("PDF yasash uchun avval biror javob oling.", false);
      return;
    }
    try {
      final pdf = pw.Document();
      final cleanText = text.replaceAll("ʻ", "'").replaceAll("ʼ", "'").replaceAll("**", "");
      pdf.addPage(
        pw.MultiPage(
          build: (pw.Context context) => [
            pw.Text("J.A.R.V.I.S. Hujjati", style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 12),
            pw.Text(cleanText, style: const pw.TextStyle(fontSize: 12)),
          ],
        ),
      );
      final dir = await getApplicationDocumentsDirectory();
      final file = File("${dir.path}/jarvis_${DateTime.now().millisecondsSinceEpoch}.pdf");
      await file.writeAsBytes(await pdf.save());
      _addMessage("✅ PDF tayyorlandi va ochilmoqda...", false);
      await OpenFilex.open(file.path);
    } catch (e) {
      _addMessage("❌ PDF xatosi: $e", false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF101726),
        title: const Row(
          children: [
            Icon(Icons.smart_toy, color: Color(0xFF00E5FF)),
            SizedBox(width: 8),
            Text("J.A.R.V.I.S.", style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(_torchOn ? Icons.flashlight_on : Icons.flashlight_off, color: const Color(0xFF00E5FF)),
            onPressed: () => _handleCommand(_torchOn ? "fonar off" : "fonar on"),
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Color(0xFF00E5FF)),
            onPressed: () => _createPdf(_lastReply),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final m = _messages[i];
                return Align(
                  alignment: m.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(12),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                    decoration: BoxDecoration(
                      color: m.isUser ? const Color(0xFF00B8D4) : const Color(0xFF1A2235),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.text,
                          style: TextStyle(color: m.isUser ? Colors.black : Colors.white, fontSize: 15),
                        ),
                        if (m.imageUrl != null) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(m.imageUrl!),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: LinearProgressIndicator(color: Color(0xFF00E5FF)),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            color: const Color(0xFF101726),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none,
                      color: _isListening ? Colors.redAccent : const Color(0xFF00E5FF)),
                  onPressed: _listen,
                ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: "Jarvis'ga buyruq yozing...",
                      hintStyle: TextStyle(color: Colors.white54),
                      border: InputBorder.none,
                    ),
                    onSubmitted: (val) {
                      if (val.trim().isNotEmpty) _handleCommand(val.trim());
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Color(0xFF00E5FF)),
                  onPressed: () {
                    if (_controller.text.trim().isNotEmpty) {
                      _handleCommand(_controller.text.trim());
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
