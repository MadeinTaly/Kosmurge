import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'main.dart';
import 'words.dart';

/// Whether a page opens here or in the browser. The login in front of a lamp reached from outside may pass through Cloudflare.
bool staysHere(Uri lamp, Uri next) =>
    const {'about', 'blob', 'data'}.contains(next.scheme) || next.host == lamp.host || (lamp.scheme == 'https' && next.scheme == 'https' && next.host.endsWith('.cloudflareaccess.com'));

/// The page of the lamp, or of Commander, as they serve it: what changes there is here at once.
class LampPage extends StatefulWidget {
  const LampPage({super.key, required this.name, required this.url});

  final String name;
  final Uri url;

  @override
  State<LampPage> createState() => _LampPageState();
}

class _LampPageState extends State<LampPage> {
  late final WebViewController web;
  bool loading = true, failed = false;

  @override
  void initState() {
    super.initState();
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(night)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) {
            final next = Uri.tryParse(r.url);
            if (!r.isMainFrame || next == null || staysHere(widget.url, next)) return NavigationDecision.navigate;
            launchUrl(next, mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) => _set(() => loading = false),
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) {
              _set(() {
                loading = false;
                failed = true;
              });
            }
          },
          onHttpAuthRequest: _signIn,
        ),
      )
      ..setOnJavaScriptAlertDialog((r) => _ask(r.message, cancel: false))
      ..setOnJavaScriptConfirmDialog((r) => _ask(r.message))
      ..loadRequest(widget.url);
    final platform = web.platform;
    if (platform is AndroidWebViewController) {
      platform.setOnShowFileSelector((_) async {
        final file = await openFile();
        return file == null ? const [] : ['${Uri.file(file.path)}'];
      });
    }
  }

  void _set(VoidCallback change) {
    if (mounted) setState(change);
  }

  Future<bool> _ask(String text, {bool cancel = true}) async {
    if (!mounted) return false;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text(text),
        actions: [
          if (cancel) TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('OK'))),
        ],
      ),
    );
    return yes ?? false;
  }

  Future<void> _signIn(HttpAuthRequest request) async {
    final user = TextEditingController(text: 'admin'), password = TextEditingController();
    final go =
        mounted &&
        (await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text(request.host),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: user,
                      autocorrect: false,
                      decoration: InputDecoration(labelText: t('User')),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      obscureText: true,
                      autofocus: true,
                      decoration: InputDecoration(labelText: t('Password')),
                      onSubmitted: (_) => Navigator.pop(c, true),
                    ),
                  ],
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c), child: Text(t('Cancel'))),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('Sign in'))),
                ],
              ),
            ) ??
            false);
    go ? request.onProceed(WebViewCredential(user: user.text, password: password.text)) : request.onCancel();
  }

  void _again() {
    setState(() {
      loading = true;
      failed = false;
    });
    web.loadRequest(widget.url);
  }

  Future<void> _back() async {
    if (!failed && await web.canGoBack()) return web.goBack();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (done, _) {
      if (!done) _back();
    },
    child: Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
        title: Text(widget.name, style: const TextStyle(fontSize: 18)),
        bottom: loading ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
        actions: [
          PopupMenuButton<VoidCallback>(
            tooltip: t('Options'),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: _again, child: Text(t('Reload'))),
              PopupMenuItem(
                value: () => launchUrl(widget.url, mode: LaunchMode.externalApplication),
                child: Text(t('Open in the browser')),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: failed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t('It does not answer. Is the phone on the same Wi-Fi?'), textAlign: TextAlign.center),
                      const SizedBox(height: 20),
                      FilledButton(onPressed: _again, child: Text(t('Try again'))),
                    ],
                  ),
                ),
              )
            : WebViewWidget(controller: web),
      ),
    ),
  );
}
