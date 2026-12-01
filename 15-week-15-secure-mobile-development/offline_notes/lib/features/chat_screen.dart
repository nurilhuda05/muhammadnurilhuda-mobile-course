import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/ai_service.dart';
import '../core/security/app_logger.dart';
import '../core/security/screen_security_service.dart';

final aiServiceProvider = Provider<AiService>((ref) => AiService());

class ChatMessage {
  final String text;
  final bool isUser;

  ChatMessage({required this.text, required this.isUser});
}

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;
  String _streamingText = '';

  @override
  void initState() {
    super.initState();
    ScreenSecurityService.setSecureScreen(true);
  }

  @override
  void dispose() {
    ScreenSecurityService.setSecureScreen(false);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final question = _controller.text.trim();
    if (question.isEmpty || _isLoading) return;

    setState(() {
      _messages.add(ChatMessage(text: question, isUser: true));
      _isLoading = true;
      _streamingText = '';
    });
    _controller.clear();

    final aiService = ref.read(aiServiceProvider);

    try {
      final response = await aiService.ask(question);
      await _simulateStreaming(response);
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(text: response, isUser: false));
        _streamingText = '';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
      if (!mounted) return;
      final safeDetail = AppLogger.sanitizeErrorMessage(e);
      final shouldOpenSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Layanan AI Sibuk'),
          content: Text(
            'Coba lagi nanti atau gunakan mode offline.\n\nDetail: $safeDetail',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Tutup'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Atur API Key'),
            ),
          ],
        ),
      );

      if (shouldOpenSettings == true && mounted) {
        _showApiKeyDialog();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _simulateStreaming(String fullText) async {
    final words = fullText.split(' ');
    final buffer = StringBuffer();
    for (final word in words) {
      if (!mounted) break;
      buffer.write('$word ');
      setState(() {
        _streamingText = buffer.toString();
      });
      await Future.delayed(const Duration(milliseconds: 35));
    }
  }

  Future<void> _showApiKeyDialog() async {
    final aiService = ref.read(aiServiceProvider);
    final hasExistingKey = await aiService.hasApiKey();

    if (!mounted) return;
    final result = await showDialog<ApiKeyDialogResult>(
      context: context,
      builder: (_) => ApiKeyDialog(hasExistingKey: hasExistingKey),
    );

    if (result == null || !mounted) return;

    if (result.shouldDelete) {
      try {
        await aiService.deleteApiKey();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('API Key berhasil dihapus dari penyimpanan aman.'),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Gagal menghapus API Key: ${AppLogger.sanitizeErrorMessage(e)}',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
      return;
    }

    final newKey = result.apiKey?.trim() ?? '';
    if (newKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'API Key tidak boleh kosong. Gunakan tombol Hapus untuk menghapus key.',
          ),
        ),
      );
      return;
    }

    try {
      await aiService.saveApiKey(newKey);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('API Key berhasil disimpan dengan aman.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menyimpan API Key: ${AppLogger.sanitizeErrorMessage(e)}',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asisten AI Catatan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.vpn_key),
            tooltip: 'Atur API Key',
            onPressed: _showApiKeyDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.shade100,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: const Text(
              'Keamanan Privasi: Jangan pernah mengirim NIK, nomor telepon, atau alamat pribadi ke AI.',
              style: TextStyle(fontSize: 12, color: Colors.black87),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length + (_streamingText.isNotEmpty ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _messages.length && _streamingText.isNotEmpty) {
                  return RepaintBoundary(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Card(
                        color: Colors.grey.shade200,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(_streamingText),
                        ),
                      ),
                    ),
                  );
                }
                final msg = _messages[index];
                return RepaintBoundary(
                  child: Align(
                    alignment: msg.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Card(
                      color: msg.isUser
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Colors.grey.shade200,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(msg.text),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: CircularProgressIndicator(),
            ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Tanyakan sesuatu tentang catatan/kampus...',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: _isLoading ? null : _sendMessage,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ApiKeyDialogResult {
  const ApiKeyDialogResult.save(this.apiKey) : shouldDelete = false;
  const ApiKeyDialogResult.delete() : apiKey = null, shouldDelete = true;

  final String? apiKey;
  final bool shouldDelete;
}

class ApiKeyDialog extends StatefulWidget {
  final bool hasExistingKey;

  const ApiKeyDialog({super.key, this.hasExistingKey = false});

  @override
  State<ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<ApiKeyDialog> {
  final TextEditingController _keyController = TextEditingController();

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Atur Gemini API Key'),
      content: TextField(
        controller: _keyController,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: 'API Key',
          hintText: widget.hasExistingKey
              ? 'API Key tersimpan. Masukkan key baru untuk mengganti'
              : 'Masukkan API Key Gemini Anda',
        ),
      ),
      actions: [
        if (widget.hasExistingKey)
          TextButton(
            onPressed: () {
              FocusScope.of(context).unfocus();
              Navigator.of(context).pop(const ApiKeyDialogResult.delete());
            },
            child: const Text('Hapus'),
          ),
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            final key = _keyController.text.trim();
            Navigator.of(context).pop(ApiKeyDialogResult.save(key));
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
