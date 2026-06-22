import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'config.dart';
import 'local_app.dart';
import 'models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');
  if (AppConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      anonKey: AppConfig.supabaseAnonKey,
    );
  }
  runApp(const IrpRspApp());
}

class IrpRspApp extends StatelessWidget {
  const IrpRspApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IRP-RSP',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff006b5f)),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: AppConfig.isSupabaseConfigured ? const AuthGate() : const LocalDashboardScreen(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = Supabase.instance.client.auth.currentSession;
        if (session == null) {
          return const AuthScreen();
        }
        return const DashboardScreen();
      },
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool loading = false;
  bool registerMode = false;

  Future<void> submit() async {
    setState(() => loading = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (registerMode) {
        await auth.signUp(email: emailController.text.trim(), password: passwordController.text);
      } else {
        await auth.signInWithPassword(email: emailController.text.trim(), password: passwordController.text);
      }
    } on AuthException catch (error) {
      showMessage(error.message);
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('IRP-RSP', style: Theme.of(context).textTheme.displaySmall),
                  const SizedBox(height: 8),
                  Text(registerMode ? 'Crear cuenta' : 'Ingresar'),
                  const SizedBox(height: 24),
                  TextField(controller: emailController, decoration: const InputDecoration(labelText: 'Email')),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    decoration: const InputDecoration(labelText: 'Contrasena'),
                    obscureText: true,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: loading ? null : submit,
                    icon: loading
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.login),
                    label: Text(registerMode ? 'Registrarme' : 'Ingresar'),
                  ),
                  TextButton(
                    onPressed: () => setState(() => registerMode = !registerMode),
                    child: Text(registerMode ? 'Ya tengo cuenta' : 'Crear una cuenta'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final api = ApiClient();
  final incomeController = TextEditingController();
  final currency = NumberFormat.currency(locale: 'es_PY', symbol: 'Gs. ', decimalDigits: 0);
  late int fiscalYear;
  Future<Dashboard>? dashboardFuture;

  String get userId => Supabase.instance.client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    fiscalYear = DateTime.now().year;
    refresh();
  }

  void refresh() {
    setState(() {
      dashboardFuture = api.loadDashboard(userId: userId, fiscalYear: fiscalYear);
    });
  }

  Future<void> saveIncome() async {
    final value = int.tryParse(incomeController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    await api.saveIncome(userId: userId, fiscalYear: fiscalYear, grossTaxedIncome: value);
    refresh();
  }

  Future<void> openScanner() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ScanInvoiceScreen(api: api, userId: userId)));
    refresh();
  }

  Future<void> export(String format) async {
    final file = await api.downloadReport(userId: userId, fiscalYear: fiscalYear, format: format);
    await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Estimacion IRP-RSP'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesion',
            onPressed: () => Supabase.instance.client.auth.signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: openScanner,
        icon: const Icon(Icons.document_scanner),
        label: const Text('Escanear'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => refresh(),
        child: FutureBuilder<Dashboard>(
          future: dashboardFuture,
          builder: (context, snapshot) {
            final dashboard = snapshot.data;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: incomeController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Ingresos anuales gravados'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(onPressed: saveIncome, icon: const Icon(Icons.save), label: const Text('Guardar')),
                  ],
                ),
                const SizedBox(height: 16),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Center(child: CircularProgressIndicator())
                else if (snapshot.hasError)
                  Text('No se pudo cargar el dashboard: ${snapshot.error}')
                else if (dashboard != null) ...[
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      MetricTile('Ingresos', currency.format(dashboard.grossTaxedIncome), Icons.account_balance_wallet),
                      MetricTile('Deducibles', currency.format(dashboard.deductibleExpenses), Icons.check_circle),
                      MetricTile('No deducibles', currency.format(dashboard.nonDeductibleExpenses), Icons.block),
                      MetricTile('Renta neta', currency.format(dashboard.taxableNetIncome), Icons.calculate),
                      MetricTile('Impuesto estimado', currency.format(dashboard.estimatedTax), Icons.receipt_long),
                      MetricTile('Facturas', dashboard.invoiceCount.toString(), Icons.folder),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('Tasa aplicada: ${(dashboard.appliedRate * 100).toStringAsFixed(0)}% - ${dashboard.bracketLabel}'),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => export('pdf'),
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('PDF'),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: () => export('xlsx'),
                        icon: const Icon(Icons.table_chart),
                        label: const Text('Excel'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('Gastos por categoria', style: Theme.of(context).textTheme.titleMedium),
                  ...dashboard.byCategory.entries.map(
                    (entry) => ListTile(
                      dense: true,
                      title: Text(entry.key),
                      trailing: Text(currency.format(entry.value)),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile(this.label, this.value, this.icon, {super.key});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon),
              const SizedBox(height: 8),
              Text(label),
              const SizedBox(height: 4),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class ScanInvoiceScreen extends StatefulWidget {
  const ScanInvoiceScreen({required this.api, required this.userId, super.key});

  final ApiClient api;
  final String userId;

  @override
  State<ScanInvoiceScreen> createState() => _ScanInvoiceScreenState();
}

class _ScanInvoiceScreenState extends State<ScanInvoiceScreen> {
  final picker = ImagePicker();
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  InvoiceExtract? extract;
  File? image;
  bool loading = false;

  @override
  void dispose() {
    recognizer.close();
    super.dispose();
  }

  Future<void> pickAndRead(ImageSource source) async {
    final picked = await picker.pickImage(source: source, imageQuality: 85);
    if (picked == null) return;
    setState(() {
      image = File(picked.path);
      loading = true;
    });
    try {
      final input = InputImage.fromFilePath(picked.path);
      final recognizedText = await recognizer.processImage(input);
      final parsed = await widget.api.parseInvoiceText(recognizedText.text);
      setState(() => extract = parsed);
    } finally {
      setState(() => loading = false);
    }
  }

  void editInvoice() {
    final current = extract;
    if (current == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => InvoiceEditScreen(
          api: widget.api,
          userId: widget.userId,
          extract: current,
          localImagePath: image?.path,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear factura')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (image != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(image!, height: 220, fit: BoxFit.cover),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: loading ? null : () => pickAndRead(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Camara'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: loading ? null : () => pickAndRead(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Galeria'),
                ),
              ),
            ],
          ),
          if (loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (extract != null) ...[
            const SizedBox(height: 16),
            Text('Confianza: ${(extract!.confidence * 100).toStringAsFixed(0)}%'),
            ...extract!.warnings.map((warning) => Text(warning, style: const TextStyle(color: Colors.orange))),
            const SizedBox(height: 12),
            ListTile(title: const Text('RUC'), subtitle: Text(extract!.ruc ?? '-')),
            ListTile(title: const Text('Timbrado'), subtitle: Text(extract!.timbrado ?? '-')),
            ListTile(title: const Text('Factura'), subtitle: Text(extract!.invoiceNumber ?? '-')),
            ListTile(title: const Text('Total'), subtitle: Text(extract!.total?.toString() ?? '-')),
            FilledButton.icon(onPressed: editInvoice, icon: const Icon(Icons.edit), label: const Text('Corregir y guardar')),
          ],
        ],
      ),
    );
  }
}

class InvoiceEditScreen extends StatefulWidget {
  const InvoiceEditScreen({
    required this.api,
    required this.userId,
    required this.extract,
    required this.localImagePath,
    super.key,
  });

  final ApiClient api;
  final String userId;
  final InvoiceExtract extract;
  final String? localImagePath;

  @override
  State<InvoiceEditScreen> createState() => _InvoiceEditScreenState();
}

class _InvoiceEditScreenState extends State<InvoiceEditScreen> {
  late final TextEditingController ruc;
  late final TextEditingController timbrado;
  late final TextEditingController invoiceNumber;
  late final TextEditingController issueDate;
  late final TextEditingController total;
  late final TextEditingController vat5;
  late final TextEditingController vat10;
  late final TextEditingController exempt;
  late final TextEditingController supplierName;
  ExpenseCategory category = ExpenseCategory.otrosDeducibles;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.extract;
    ruc = TextEditingController(text: e.ruc ?? '');
    timbrado = TextEditingController(text: e.timbrado ?? '');
    invoiceNumber = TextEditingController(text: e.invoiceNumber ?? '');
    issueDate = TextEditingController(text: e.issueDate?.toIso8601String().split('T').first ?? '');
    total = TextEditingController(text: (e.total ?? 0).toString());
    vat5 = TextEditingController(text: e.vat5.toString());
    vat10 = TextEditingController(text: e.vat10.toString());
    exempt = TextEditingController(text: e.exempt.toString());
    supplierName = TextEditingController();
  }

  int readInt(TextEditingController controller) {
    return int.tryParse(controller.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
  }

  Future<void> save() async {
    setState(() => saving = true);
    try {
      final storedImagePath = await uploadInvoiceImage();
      await widget.api.saveInvoice(
        userId: widget.userId,
        extract: widget.extract,
        category: category,
        supplierName: supplierName.text.trim().isEmpty ? null : supplierName.text.trim(),
        imagePath: storedImagePath,
        total: readInt(total),
        vat5: readInt(vat5),
        vat10: readInt(vat10),
        exempt: readInt(exempt),
        ruc: ruc.text.trim().isEmpty ? null : ruc.text.trim(),
        timbrado: timbrado.text.trim().isEmpty ? null : timbrado.text.trim(),
        invoiceNumber: invoiceNumber.text.trim().isEmpty ? null : invoiceNumber.text.trim(),
        issueDate: DateTime.tryParse(issueDate.text.trim()),
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<String?> uploadInvoiceImage() async {
    final path = widget.localImagePath;
    if (path == null) return null;
    final extension = path.split('.').last;
    final storagePath = '${widget.userId}/${DateTime.now().millisecondsSinceEpoch}.$extension';
    await Supabase.instance.client.storage.from('invoices').upload(storagePath, File(path));
    return storagePath;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Corregir factura')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: supplierName, decoration: const InputDecoration(labelText: 'Proveedor')),
          const SizedBox(height: 12),
          TextField(controller: ruc, decoration: const InputDecoration(labelText: 'RUC')),
          const SizedBox(height: 12),
          TextField(controller: timbrado, decoration: const InputDecoration(labelText: 'Timbrado')),
          const SizedBox(height: 12),
          TextField(controller: invoiceNumber, decoration: const InputDecoration(labelText: 'Numero de factura')),
          const SizedBox(height: 12),
          TextField(controller: issueDate, decoration: const InputDecoration(labelText: 'Fecha YYYY-MM-DD')),
          const SizedBox(height: 12),
          DropdownButtonFormField<ExpenseCategory>(
            value: category,
            decoration: const InputDecoration(labelText: 'Categoria'),
            items: ExpenseCategory.values
                .map((item) => DropdownMenuItem(value: item, child: Text(item.label)))
                .toList(),
            onChanged: (value) => setState(() => category = value ?? category),
          ),
          const SizedBox(height: 12),
          TextField(controller: total, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total')),
          const SizedBox(height: 12),
          TextField(controller: vat5, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'IVA 5%')),
          const SizedBox(height: 12),
          TextField(controller: vat10, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'IVA 10%')),
          const SizedBox(height: 12),
          TextField(controller: exempt, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Exentas')),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: saving ? null : save,
            icon: saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save),
            label: const Text('Guardar factura'),
          ),
        ],
      ),
    );
  }
}
