enum ExpenseCategory {
  salud,
  educacion,
  alimentacion,
  vestimenta,
  vivienda,
  serviciosBasicos,
  transporte,
  otrosDeducibles,
  noDeducible,
}

extension ExpenseCategoryX on ExpenseCategory {
  String get apiValue {
    return switch (this) {
      ExpenseCategory.salud => 'salud',
      ExpenseCategory.educacion => 'educacion',
      ExpenseCategory.alimentacion => 'alimentacion',
      ExpenseCategory.vestimenta => 'vestimenta',
      ExpenseCategory.vivienda => 'vivienda',
      ExpenseCategory.serviciosBasicos => 'servicios_basicos',
      ExpenseCategory.transporte => 'transporte',
      ExpenseCategory.otrosDeducibles => 'otros_deducibles',
      ExpenseCategory.noDeducible => 'no_deducible',
    };
  }

  String get label {
    return switch (this) {
      ExpenseCategory.salud => 'Salud',
      ExpenseCategory.educacion => 'Educacion',
      ExpenseCategory.alimentacion => 'Alimentacion',
      ExpenseCategory.vestimenta => 'Vestimenta',
      ExpenseCategory.vivienda => 'Vivienda',
      ExpenseCategory.serviciosBasicos => 'Servicios basicos',
      ExpenseCategory.transporte => 'Transporte',
      ExpenseCategory.otrosDeducibles => 'Otros deducibles',
      ExpenseCategory.noDeducible => 'No deducible',
    };
  }
}

class InvoiceExtract {
  InvoiceExtract({
    this.ruc,
    this.timbrado,
    this.invoiceNumber,
    this.issueDate,
    this.total,
    this.vat5 = 0,
    this.vat10 = 0,
    this.exempt = 0,
    required this.rawText,
    this.confidence = 0,
    this.warnings = const [],
  });

  final String? ruc;
  final String? timbrado;
  final String? invoiceNumber;
  final DateTime? issueDate;
  final int? total;
  final int vat5;
  final int vat10;
  final int exempt;
  final String rawText;
  final double confidence;
  final List<String> warnings;

  factory InvoiceExtract.fromJson(Map<String, dynamic> json) {
    return InvoiceExtract(
      ruc: json['ruc'] as String?,
      timbrado: json['timbrado'] as String?,
      invoiceNumber: json['invoice_number'] as String?,
      issueDate: json['issue_date'] == null ? null : DateTime.tryParse(json['issue_date'] as String),
      total: json['total'] as int?,
      vat5: json['vat_5'] as int? ?? 0,
      vat10: json['vat_10'] as int? ?? 0,
      exempt: json['exempt'] as int? ?? 0,
      rawText: json['raw_text'] as String? ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      warnings: (json['warnings'] as List<dynamic>? ?? []).map((item) => item.toString()).toList(),
    );
  }
}

class Dashboard {
  Dashboard({
    required this.grossTaxedIncome,
    required this.deductibleExpenses,
    required this.nonDeductibleExpenses,
    required this.taxableNetIncome,
    required this.appliedRate,
    required this.estimatedTax,
    required this.bracketLabel,
    required this.invoiceCount,
    required this.byCategory,
  });

  final int grossTaxedIncome;
  final int deductibleExpenses;
  final int nonDeductibleExpenses;
  final int taxableNetIncome;
  final double appliedRate;
  final int estimatedTax;
  final String bracketLabel;
  final int invoiceCount;
  final Map<String, int> byCategory;

  factory Dashboard.fromJson(Map<String, dynamic> json) {
    final estimate = json['estimate'] as Map<String, dynamic>;
    final categories = json['by_category'] as Map<String, dynamic>? ?? {};
    return Dashboard(
      grossTaxedIncome: estimate['gross_taxed_income'] as int? ?? 0,
      deductibleExpenses: estimate['deductible_expenses'] as int? ?? 0,
      nonDeductibleExpenses: estimate['non_deductible_expenses'] as int? ?? 0,
      taxableNetIncome: estimate['taxable_net_income'] as int? ?? 0,
      appliedRate: (estimate['applied_rate'] as num?)?.toDouble() ?? 0,
      estimatedTax: estimate['estimated_tax'] as int? ?? 0,
      bracketLabel: estimate['bracket_label'] as String? ?? '',
      invoiceCount: json['invoice_count'] as int? ?? 0,
      byCategory: categories.map((key, value) => MapEntry(key, value as int? ?? 0)),
    );
  }
}
