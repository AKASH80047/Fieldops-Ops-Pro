import 'package:equatable/equatable.dart';

String formatInr(num value) {
  final rounded = value.roundToDouble();
  if ((value.toDouble() - rounded).abs() < 0.005) {
    return '₹${rounded.toInt()}';
  }
  return '₹${value.toStringAsFixed(2)}';
}

class CustomerAccount extends Equatable {
  const CustomerAccount({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
  });

  final String id, name, email;
  final String? phone;

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    if (parts.isEmpty) return 'C';
    return parts.map((part) => part[0].toUpperCase()).join();
  }

  @override
  List<Object?> get props => [id, name, email, phone];
}

class PaginatedResult<T> extends Equatable {
  const PaginatedResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<T> items;
  final int page, limit, total;

  bool get hasMore =>
      items.isNotEmpty && ((page - 1) * limit + items.length) < total;

  @override
  List<Object?> get props => [items, page, limit, total];
}

class ServiceItem extends Equatable {
  const ServiceItem(
    this.id,
    this.name,
    this.category,
    this.price,
    this.rating,
    this.minutes,
    this.icon, {
    this.categoryId,
    this.description,
    this.exactBasePrice,
    this.pricingType = 'FIXED',
    this.maxPriceAmount,
    this.taxRate = 0,
    this.supportedPostalCodes,
  });

  final String id, name, category, pricingType;
  final int price, minutes, icon;
  final double rating;
  final String? categoryId, description;
  final double? exactBasePrice, maxPriceAmount;
  final double taxRate;
  final List<String>? supportedPostalCodes;

  double get basePriceAmount => exactBasePrice ?? price.toDouble();
  bool get isRangePricing =>
      pricingType.toUpperCase() == 'RANGE' &&
      maxPriceAmount != null &&
      maxPriceAmount! >= basePriceAmount;
  double get effectiveMaxPrice =>
      isRangePricing ? maxPriceAmount! : basePriceAmount;
  String get priceLabel => isRangePricing
      ? '${formatInr(basePriceAmount)} – ${formatInr(maxPriceAmount!)}'
      : formatInr(basePriceAmount);
  double get estimatedTaxAmount =>
      ((basePriceAmount * taxRate / 100) * 100).roundToDouble() / 100;
  double get estimatedTotalAmount =>
      ((basePriceAmount + estimatedTaxAmount) * 100).roundToDouble() / 100;

  bool matchesBudgetFilter(String budget) => switch (budget) {
    'Under ₹500' => basePriceAmount < 500,
    '₹500–₹1000' => effectiveMaxPrice >= 500 && basePriceAmount <= 1000,
    '₹1000+' => effectiveMaxPrice > 1000,
    'Fixed price' => !isRangePricing,
    'Price range' => isRangePricing,
    _ => true,
  };

  bool supportsPostalCode(String postalCode) =>
      supportedPostalCodes == null ||
      supportedPostalCodes!.contains(postalCode.trim());

  @override
  List<Object?> get props => [
    id,
    name,
    category,
    price,
    rating,
    minutes,
    icon,
    categoryId,
    description,
    exactBasePrice,
    pricingType,
    maxPriceAmount,
    taxRate,
    supportedPostalCodes,
  ];
}

class ServiceCategoryItem extends Equatable {
  const ServiceCategoryItem(
    this.id,
    this.name, {
    this.description,
    this.displayOrder = 0,
    this.imageObjectKey,
  });

  final String id, name;
  final String? description, imageObjectKey;
  final int displayOrder;

  @override
  List<Object?> get props => [
    id,
    name,
    description,
    displayOrder,
    imageObjectKey,
  ];
}

class CustomerAddress extends Equatable {
  const CustomerAddress({
    required this.id,
    required this.label,
    required this.line1,
    this.line2,
    required this.city,
    required this.state,
    required this.postalCode,
  });
  final String id, label, line1, city, state, postalCode;
  final String? line2;
  String get formatted => [
    line1,
    if (line2 != null && line2!.isNotEmpty) line2!,
    city,
    state,
    postalCode,
  ].join(', ');
  @override
  List<Object?> get props => [id, label, line1, line2, city, state, postalCode];
}

class CustomerBooking extends Equatable {
  const CustomerBooking(
    this.id,
    this.service,
    this.date,
    this.price,
    this.status, {
    this.scheduledAt,
    this.address,
    this.subtotal,
    this.tax,
    this.idempotencyKey,
    this.serviceId,
    this.instructions,
    this.rawStatus,
    this.jobStatus,
    this.technicianName,
    this.exactTotal,
    this.exactSubtotal,
    this.exactTax,
    this.invoiceNumber,
    this.createdAt,
  });

  final String id, service, date, status;
  final int price;
  final DateTime? scheduledAt, createdAt;
  final CustomerAddress? address;
  final int? subtotal, tax;
  final String? idempotencyKey,
      serviceId,
      instructions,
      rawStatus,
      jobStatus,
      technicianName,
      invoiceNumber;
  final double? exactTotal, exactSubtotal, exactTax;

  double get totalAmount => exactTotal ?? price.toDouble();
  double? get subtotalAmount => exactSubtotal ?? subtotal?.toDouble();
  double? get taxAmount => exactTax ?? tax?.toDouble();

  String get displayStatus {
    final code = rawStatus?.toUpperCase();
    return switch (code) {
      'PENDING' => 'Pending',
      'CONFIRMED' => 'Confirmed',
      'ASSIGNED' => 'Assigned',
      'IN_PROGRESS' => 'In progress',
      'COMPLETED' => 'Completed',
      'CANCELLED' => 'Cancelled',
      _ => status,
    };
  }

  @override
  List<Object?> get props => [
    id,
    service,
    date,
    price,
    status,
    scheduledAt,
    address,
    subtotal,
    tax,
    idempotencyKey,
    serviceId,
    instructions,
    rawStatus,
    jobStatus,
    technicianName,
    exactTotal,
    exactSubtotal,
    exactTax,
    invoiceNumber,
    createdAt,
  ];
}

class SupportTicket extends Equatable {
  const SupportTicket(this.id, this.subject, this.status);
  final String id, subject, status;
  @override
  List<Object?> get props => [id, subject, status];
}
