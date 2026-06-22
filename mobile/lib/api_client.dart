import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'config.dart';
import 'models.dart';

class ApiClient {
  ApiClient() : _dio = Dio(BaseOptions(baseUrl: '${AppConfig.apiBaseUrl}/api'));

  final Dio _dio;

  Future<InvoiceExtract> parseInvoiceText(String rawText) async {
    final response = await _dio.post('/invoices/parse', data: {'raw_text': rawText});
    return InvoiceExtract.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> saveIncome({
    required String userId,
    required int fiscalYear,
    required int grossTaxedIncome,
  }) async {
    await _dio.put(
      '/income',
      data: {
        'user_id': userId,
        'fiscal_year': fiscalYear,
        'gross_taxed_income': grossTaxedIncome,
      },
    );
  }

  Future<void> saveInvoice({
    required String userId,
    required InvoiceExtract extract,
    required ExpenseCategory category,
    required String? supplierName,
    required String? imagePath,
    required int total,
    required int vat5,
    required int vat10,
    required int exempt,
    required String? ruc,
    required String? timbrado,
    required String? invoiceNumber,
    required DateTime? issueDate,
  }) async {
    await _dio.post(
      '/invoices',
      data: {
        'user_id': userId,
        'ruc': ruc,
        'timbrado': timbrado,
        'invoice_number': invoiceNumber,
        'issue_date': issueDate?.toIso8601String().split('T').first,
        'total': total,
        'vat_5': vat5,
        'vat_10': vat10,
        'exempt': exempt,
        'category': category.apiValue,
        'supplier_name': supplierName,
        'raw_text': extract.rawText,
        'image_path': imagePath,
      },
    );
  }

  Future<Dashboard> loadDashboard({
    required String userId,
    required int fiscalYear,
  }) async {
    final response = await _dio.get(
      '/dashboard',
      queryParameters: {'user_id': userId, 'fiscal_year': fiscalYear},
    );
    return Dashboard.fromJson(response.data as Map<String, dynamic>);
  }

  Future<File> downloadReport({
    required String userId,
    required int fiscalYear,
    required String format,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/irp_rsp_$fiscalYear.$format');
    await _dio.download(
      '/reports/$format',
      file.path,
      queryParameters: {'user_id': userId, 'fiscal_year': fiscalYear},
    );
    return file;
  }
}
