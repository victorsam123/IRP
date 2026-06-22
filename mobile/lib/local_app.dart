import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';
import 'models.dart';

class LocalInvoice {
  LocalInvoice({
    required this.id,
    this.ruc,
    this.timbrado,
    this.invoiceNumber,
    this.issueDate,
    required this.total,
    required this.vat5,
    required this.vat10,
    required this.exempt,
    required this.category,
    this.supplierName,
    this.imagePath,
    this.rawText,
  });

  final String id;
  final String? ruc;
  final String? timbrado;
  final String? invoiceNumber;
  final DateTime? issueDate;
  final int total;
  final int vat5;
  final int vat10;
  final int exempt;
  final ExpenseCategory category;
  final String? supplierName;
  final String? imagePath;
  final String? rawText;

  bool get isDeductible => category != ExpenseCategory.noDeducible;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'ruc': ruc,
      'timbrado': timbrado,
      'invoiceNumber': invoiceNumber,
      'issueDate': issueDate?.toIso8601String(),
      'total': total,
      'vat5': vat5,
      'vat10': vat10,
      'exempt': exempt,
      'category': category.name,
      'supplierName': supplierName,
      'imagePath': imagePath,
      'rawText': rawText,
    };
  }

  factory LocalInvoice.fromJson(Map<String, dynamic> json) {
    return LocalInvoice(
      id: json['id'] as String,
      ruc: json['ruc'] as String?,
      timbrado: json['timbrado'] as String?,
      invoiceNumber: json['invoiceNumber'] as String?,
      issueDate: json['issueDate'] == null ? null : DateTime.tryParse(json['issueDate'] as String),
      total: json['total'] as int? ?? 0,
      vat5: json['vat5'] as int? ?? 0,
      vat10: json['vat10'] as int? ?? 0,
      exempt: json['exempt'] as int? ?? 0,
      category: ExpenseCategory.values.firstWhere(
        (item) => item.name == json['category'],
        orElse: () => ExpenseCategory.otrosDeducibles,
      ),
      supplierName: json['supplierName'] as String?,
      imagePath: json['imagePath'] as String?,
      rawText: json['rawText'] as String?,
    );
  }
}

class LocalData {
  LocalData({required this.income, required this.invoices});

  final int income;
  final List<LocalInvoice> invoices;

  Map<String, dynamic> toJson() {
    return {
      'income': income,
      'invoices': invoices.map((invoice) => invoice.toJson()).toList(),
    };
  }

  factory LocalData.empty() => LocalData(income: 0, invoices: []);

  factory LocalData.fromJson(Map<String, dynamic> json) {
    final invoices = (json['invoices'] as List<dynamic>? ?? [])
        .map((item) => LocalInvoice.fromJson(item as Map<String, dynamic>))
        .toList();
    return LocalData(income: json['income'] as int? ?? 0, invoices: invoices);
  }
}

class LocalStore {
  Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/irp_rsp_local.json');
  }

  Future<LocalData> load() async {
    final file = await _file();
    if (!await file.exists()) return LocalData.empty();
    return LocalData.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
  }

  Future<void> save(LocalData data) async {
    final file = await _file();
    await file.writeAsString(jsonEncode(data.toJson()));
  }
}

class LocalDashboardScreen extends StatefulWidget {
  const LocalDashboardScreen({super.key});

  @override
  State<LocalDashboardScreen> createState() => _LocalDashboardScreenState();
}

class _LocalDashboardScreenState extends State<LocalDashboardScreen> {
  final store = LocalStore();
  final api = ApiClient();
  final incomeController = TextEditingController(text: '0');
  final currency = NumberFormat.currency(locale: 'es_PY', symbol: 'Gs. ', decimalDigits: 0);
  LocalData data = LocalData.empty();
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final loaded = await store.load();
    setState(() {
      data = loaded;
      incomeController.text = loaded.income.toString();
      loading = false;
    });
  }

  Future<void> persist(LocalData next) async {
    await store.save(next);
    setState(() => data = next);
  }

  int get deductible => data.invoices.where((item) => item.isDeductible).fold(0, (sum, item) => sum + item.total);
  int get nonDeductible => data.invoices.where((item) => !item.isDeductible).fold(0, (sum, item) => sum + item.total);
  int get taxable => (data.income - deductible).clamp(0, 1 << 62).toInt();

  double get rate {
    if (taxable <= 0) return 0;
    if (taxable <= 50000000) return 0.08;
    if (taxable <= 150000000) return 0.09;
    return 0.10;
  }

  String get bracketLabel {
    if (taxable <= 0) return 'Sin renta neta imponible';
    if (taxable <= 50000000) return 'Hasta Gs. 50.000.000';
    if (taxable <= 150000000) return 'Gs. 50.000.001 a Gs. 150.000.000';
    return 'Mas de Gs. 150.000.000';
  }

  int get tax => (taxable * rate).round();

  Map<ExpenseCategory, int> get byCategory {
    final result = <ExpenseCategory, int>{};
    for (final invoice in data.invoices) {
      result[invoice.category] = (result[invoice.category] ?? 0) + invoice.total;
    }
    return result;
  }

  Future<void> saveIncome() async {
    final value = int.tryParse(incomeController.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
    await persist(LocalData(income: value, invoices: data.invoices));
  }

  Future<void> scan() async {
    final invoice = await Navigator.of(context).push<LocalInvoice>(
      MaterialPageRoute(builder: (_) => LocalScanScreen(api: api)),
    );
    if (invoice == null) return;
    await persist(LocalData(income: data.income, invoices: [invoice, ...data.invoices]));
  }

  Future<void> edit(LocalInvoice invoice) async {
    final edited = await Navigator.of(context).push<LocalInvoice>(
      MaterialPageRoute(builder: (_) => LocalInvoiceEditScreen(initialInvoice: invoice)),
    );
    if (edited == null) return;
    await persist(
      LocalData(
        income: data.income,
        invoices: data.invoices.map((item) => item.id == edited.id ? edited : item).toList(),
      ),
    );
  }

  Future<void> delete(LocalInvoice invoice) async {
    await persist(LocalData(income: data.income, invoices: data.invoices.where((item) => item.id != invoice.id).toList()));
  }

  Future<void> exportCsv() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/irp_rsp_reporte.csv');
    final rows = [
      ['Fecha', 'RUC', 'Timbrado', 'Factura', 'Categoria', 'Total', 'IVA 5%', 'IVA 10%', 'Exentas'],
      ...data.invoices.map(
        (invoice) => [
          invoice.issueDate?.toIso8601String().split('T').first ?? '',
          invoice.ruc ?? '',
          invoice.timbrado ?? '',
          invoice.invoiceNumber ?? '',
          invoice.category.label,
          invoice.total.toString(),
          invoice.vat5.toString(),
          invoice.vat10.toString(),
          invoice.exempt.toString(),
        ],
      ),
    ];
    await file.writeAsString(rows.map((row) => row.map((cell) => '"${cell.replaceAll('"', '""')}"').join(',')).join('\n'));
    await launchUrl(Uri.file(file.path), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('IRP-RSP'),
        actions: [
          IconButton(onPressed: exportCsv, icon: const Icon(Icons.table_chart), tooltip: 'Exportar CSV'),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: scan,
        icon: const Icon(Icons.document_scanner),
        label: const Text('Escanear'),
      ),
      body: ListView(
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
              const SizedBox(width: 10),
              FilledButton.icon(onPressed: saveIncome, icon: const Icon(Icons.save), label: const Text('Guardar')),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _MetricTile('Ingresos', currency.format(data.income), Icons.account_balance_wallet),
              _MetricTile('Deducibles', currency.format(deductible), Icons.check_circle),
              _MetricTile('No deducibles', currency.format(nonDeductible), Icons.block),
              _MetricTile('Renta neta', currency.format(taxable), Icons.calculate),
              _MetricTile('Impuesto', currency.format(tax), Icons.receipt_long),
              _MetricTile('Facturas', data.invoices.length.toString(), Icons.folder),
            ],
          ),
          const SizedBox(height: 16),
          Text('Tasa aplicada: ${(rate * 100).toStringAsFixed(0)}% - $bracketLabel'),
          const SizedBox(height: 16),
          Text('Gastos por categoria', style: Theme.of(context).textTheme.titleMedium),
          if (byCategory.isEmpty)
            const ListTile(title: Text('Sin gastos cargados.'))
          else
            ...byCategory.entries.map((entry) => ListTile(title: Text(entry.key.label), trailing: Text(currency.format(entry.value)))),
          const SizedBox(height: 16),
          Text('Facturas', style: Theme.of(context).textTheme.titleMedium),
          if (data.invoices.isEmpty)
            const ListTile(title: Text('Sin facturas cargadas.'))
          else
            ...data.invoices.map(
              (invoice) => Card(
                child: ListTile(
                  title: Text(invoice.invoiceNumber ?? invoice.supplierName ?? 'Factura'),
                  subtitle: Text('${invoice.ruc ?? '-'} · ${invoice.category.label}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) => value == 'edit' ? edit(invoice) : delete(invoice),
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Editar')),
                      PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 164,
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

class LocalScanScreen extends StatefulWidget {
  const LocalScanScreen({required this.api, super.key});

  final ApiClient api;

  @override
  State<LocalScanScreen> createState() => _LocalScanScreenState();
}

class _LocalScanScreenState extends State<LocalScanScreen> {
  final picker = ImagePicker();
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  InvoiceExtract? extract;
  String? imagePath;
  bool loading = false;

  @override
  void dispose() {
    recognizer.close();
    super.dispose();
  }

  Future<void> pick(ImageSource source) async {
    final picked = await picker.pickImage(source: source, imageQuality: 85);
    if (picked == null) return;
    setState(() {
      loading = true;
      imagePath = picked.path;
    });
    try {
      final recognized = await recognizer.processImage(InputImage.fromFilePath(picked.path));
      InvoiceExtract parsed;
      try {
        parsed = await widget.api.parseInvoiceText(recognized.text);
      } on DioException {
        parsed = parseInvoiceTextLocally(recognized.text);
      }
      setState(() => extract = parsed);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> continueToEdit() async {
    final current = extract;
    if (current == null) return;
    final invoice = await Navigator.of(context).push<LocalInvoice>(
      MaterialPageRoute(builder: (_) => LocalInvoiceEditScreen(extract: current, imagePath: imagePath)),
    );
    if (invoice == null || !mounted) return;
    Navigator.of(context).pop(invoice);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear factura')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (imagePath != null) Image.file(File(imagePath!), height: 220, fit: BoxFit.cover),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(onPressed: loading ? null : () => pick(ImageSource.camera), icon: const Icon(Icons.photo_camera), label: const Text('Camara')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(onPressed: loading ? null : () => pick(ImageSource.gallery), icon: const Icon(Icons.photo_library), label: const Text('Galeria')),
              ),
            ],
          ),
          if (loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (extract != null) ...[
            const SizedBox(height: 16),
            Text('Confianza: ${(extract!.confidence * 100).toStringAsFixed(0)}%'),
            ...extract!.warnings.map((warning) => Text(warning, style: const TextStyle(color: Colors.orange))),
            ListTile(title: const Text('RUC'), subtitle: Text(extract!.ruc ?? '-')),
            ListTile(title: const Text('Timbrado'), subtitle: Text(extract!.timbrado ?? '-')),
            ListTile(title: const Text('Factura'), subtitle: Text(extract!.invoiceNumber ?? '-')),
            ListTile(title: const Text('Total'), subtitle: Text(extract!.total?.toString() ?? '-')),
            FilledButton.icon(onPressed: continueToEdit, icon: const Icon(Icons.edit), label: const Text('Corregir y guardar')),
          ],
        ],
      ),
    );
  }
}

class LocalInvoiceEditScreen extends StatefulWidget {
  const LocalInvoiceEditScreen({this.extract, this.imagePath, this.initialInvoice, super.key});

  final InvoiceExtract? extract;
  final String? imagePath;
  final LocalInvoice? initialInvoice;

  @override
  State<LocalInvoiceEditScreen> createState() => _LocalInvoiceEditScreenState();
}

class _LocalInvoiceEditScreenState extends State<LocalInvoiceEditScreen> {
  late final TextEditingController ruc;
  late final TextEditingController timbrado;
  late final TextEditingController invoiceNumber;
  late final TextEditingController issueDate;
  late final TextEditingController total;
  late final TextEditingController vat5;
  late final TextEditingController vat10;
  late final TextEditingController exempt;
  late final TextEditingController supplierName;
  late ExpenseCategory category;

  @override
  void initState() {
    super.initState();
    final extract = widget.extract;
    final invoice = widget.initialInvoice;
    ruc = TextEditingController(text: invoice?.ruc ?? extract?.ruc ?? '');
    timbrado = TextEditingController(text: invoice?.timbrado ?? extract?.timbrado ?? '');
    invoiceNumber = TextEditingController(text: invoice?.invoiceNumber ?? extract?.invoiceNumber ?? '');
    final date = invoice?.issueDate ?? extract?.issueDate;
    issueDate = TextEditingController(text: date?.toIso8601String().split('T').first ?? '');
    total = TextEditingController(text: (invoice?.total ?? extract?.total ?? 0).toString());
    vat5 = TextEditingController(text: (invoice?.vat5 ?? extract?.vat5 ?? 0).toString());
    vat10 = TextEditingController(text: (invoice?.vat10 ?? extract?.vat10 ?? 0).toString());
    exempt = TextEditingController(text: (invoice?.exempt ?? extract?.exempt ?? 0).toString());
    supplierName = TextEditingController(text: invoice?.supplierName ?? '');
    category = invoice?.category ?? ExpenseCategory.otrosDeducibles;
  }

  int readInt(TextEditingController controller) => int.tryParse(controller.text.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;

  void save() {
    Navigator.of(context).pop(
      LocalInvoice(
        id: widget.initialInvoice?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        ruc: ruc.text.trim().isEmpty ? null : ruc.text.trim(),
        timbrado: timbrado.text.trim().isEmpty ? null : timbrado.text.trim(),
        invoiceNumber: invoiceNumber.text.trim().isEmpty ? null : invoiceNumber.text.trim(),
        issueDate: DateTime.tryParse(issueDate.text.trim()),
        total: readInt(total),
        vat5: readInt(vat5),
        vat10: readInt(vat10),
        exempt: readInt(exempt),
        category: category,
        supplierName: supplierName.text.trim().isEmpty ? null : supplierName.text.trim(),
        imagePath: widget.initialInvoice?.imagePath ?? widget.imagePath,
        rawText: widget.initialInvoice?.rawText ?? widget.extract?.rawText,
      ),
    );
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
            items: ExpenseCategory.values.map((item) => DropdownMenuItem(value: item, child: Text(item.label))).toList(),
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
          FilledButton.icon(onPressed: save, icon: const Icon(Icons.save), label: const Text('Guardar factura')),
        ],
      ),
    );
  }
}

InvoiceExtract parseInvoiceTextLocally(String rawText) {
  final text = rawText.replaceAll(RegExp(r'\s+'), ' ');
  final ruc = RegExp(r'\b\d{6,8}-\d\b').firstMatch(text)?.group(0);
  final timbrado = RegExp(r'timbrado\D*(\d{8,12})', caseSensitive: false).firstMatch(text)?.group(1);
  final invoiceNumber = RegExp(r'\b\d{3}-\d{3}-\d{6,9}\b').firstMatch(text)?.group(0);
  final rawDate = RegExp(r'\b(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})\b').firstMatch(text)?.group(1);
  final issueDate = _parseDate(rawDate);
  final total = _findAmount(text, ['total a pagar', 'total']);
  final vat5 = _findAmount(text, ['iva 5%', 'iva 5', '5%']);
  final vat10 = _findAmount(text, ['iva 10%', 'iva 10', '10%']);
  final exempt = _findAmount(text, ['exentas', 'exenta']);
  final detected = [ruc, timbrado, invoiceNumber, issueDate, total].where((item) => item != null).length;
  return InvoiceExtract(
    ruc: ruc,
    timbrado: timbrado,
    invoiceNumber: invoiceNumber,
    issueDate: issueDate,
    total: total,
    vat5: vat5 ?? 0,
    vat10: vat10 ?? 0,
    exempt: exempt ?? 0,
    rawText: rawText,
    confidence: detected / 5,
    warnings: [
      if (ruc == null) 'No se detecto RUC.',
      if (timbrado == null) 'No se detecto timbrado.',
      if (invoiceNumber == null) 'No se detecto numero de factura.',
      if (issueDate == null) 'No se detecto fecha.',
      if (total == null) 'No se detecto total.',
    ],
  );
}

int? _findAmount(String text, List<String> labels) {
  for (final label in labels) {
    final escaped = RegExp.escape(label);
    final match = RegExp('$escaped\\D*([\\d.,]+)', caseSensitive: false).firstMatch(text);
    if (match != null) {
      final normalized = match.group(1)!.replaceAll(RegExp(r'[^\d]'), '');
      return int.tryParse(normalized);
    }
  }
  return null;
}

DateTime? _parseDate(String? value) {
  if (value == null) return null;
  final parts = value.split(RegExp(r'[/-]')).map(int.tryParse).toList();
  if (parts.length != 3 || parts.any((item) => item == null)) return null;
  final year = parts[2]! < 100 ? 2000 + parts[2]! : parts[2]!;
  return DateTime.tryParse('$year-${parts[1].toString().padLeft(2, '0')}-${parts[0].toString().padLeft(2, '0')}');
}
