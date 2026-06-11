import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';

class OccupancyPdfService {
  static Future<Uint8List> buildPdf({
    required PdfPageFormat pageFormat,
    required Map<String, dynamic> shelterInfo,
    required List<Map<String, Object>> families,
    required String managerName,
    required String reportId,
  }) async {
    final pdf = pw.Document();

    // Load logo if available
    Uint8List? logoBytes;
    try {
      logoBytes = await rootBundle
          .load('assets/images/logot.png')
          .then((b) => b.buffer.asUint8List());
    } catch (_) {
      logoBytes = null;
    }

    // compute stats
    final totalFamilies = families.length;
    int totalOccupants = 0;
    int male = 0;
    int female = 0;
    for (final f in families) {
      final members = (f['members'] as List);
      totalOccupants += members.length;
      for (final m in members) {
        final data = (m is Map)
            ? m as Map<String, dynamic>
            : (m is dynamic && m.data != null)
            ? m.data() as Map<String, dynamic>
            : <String, dynamic>{};
        final gender = (data['gender'] ?? '').toString().toLowerCase();
        if (gender.contains('female') || gender == 'f') female++;
        if (gender.contains('male') || gender == 'm') male++;
      }
    }

    final capacity = shelterInfo['capacity'] ?? shelterInfo['cap'] ?? '';
    final occupancyPercent = (capacity is int && capacity > 0)
        ? (totalOccupants / capacity * 100)
        : 0.0;
    final generatedAt = DateTime.now();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        header: (pw.Context ctx) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                if (logoBytes != null)
                  pw.Container(
                    width: 56,
                    height: 56,
                    child: pw.Image(pw.MemoryImage(logoBytes)),
                  ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Flood Relief Shelter Management System',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Shelter Occupancy Report',
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
        footer: (pw.Context ctx) => pw.Container(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey),
          ),
        ),
        build: (pw.Context ctx) => [
          // shelter info two-column
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Shelter Information',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Shelter Name: ${shelterInfo['name'] ?? shelterInfo['shelterName'] ?? ''}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Address: ${shelterInfo['address'] ?? ''}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Details',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Shelter ID: ${shelterInfo['id'] ?? shelterInfo['shelterId'] ?? ''}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Capacity: ${capacity.toString()}',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Current Occupancy: $totalOccupants',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.Text(
                      'Generated At: ${generatedAt.toLocal().toString().split('.').first}',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey,
                      ),
                    ),
                    pw.Text(
                      'Report ID: $reportId',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: PdfColors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          pw.SizedBox(height: 8),

          // Summary row
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Text(
                  'Total Families: $totalFamilies',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  'Total Occupants: $totalOccupants',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  'Male: $male',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  'Female: $female',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  'Occupancy: ${occupancyPercent.toStringAsFixed(1)}%',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
            ],
          ),

          pw.SizedBox(height: 8),

          // families
          for (final f in families) ...[
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Family Name: ${(f['familyDoc'] as dynamic) is Map ? (f['familyDoc'] as Map)['familyName'] ?? '' : (f['familyDoc'] as dynamic).data()?['familyName'] ?? ''}',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Row(
                  children: [
                    pw.Expanded(
                      child: pw.Text(
                        'Contact Person: ${(f['familyDoc'] as dynamic) is Map ? (f['familyDoc'] as Map)['contactName'] ?? '' : (f['familyDoc'] as dynamic).data()?['contactName'] ?? ''}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        'Phone Number: ${(f['familyDoc'] as dynamic) is Map ? (f['familyDoc'] as Map)['phoneNumber'] ?? '' : (f['familyDoc'] as dynamic).data()?['phoneNumber'] ?? ''}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        'Total Members: ${(f['familyDoc'] as dynamic) is Map ? (f['familyDoc'] as Map)['memberCount'] ?? (f['members'] as List).length : (f['familyDoc'] as dynamic).data()?['memberCount'] ?? (f['members'] as List).length}',
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    ),
                  ],
                ),

                pw.SizedBox(height: 4),

                pw.Table.fromTextArray(
                  headers: ['No.', 'Full Name', 'IC Number', 'Age', 'Gender'],
                  data: List<List<String>>.generate(
                    (f['members'] as List).length,
                    (i) {
                      final m = (f['members'] as List)[i] as dynamic;
                      final md = (m is Map)
                          ? m as Map<String, dynamic>
                          : (m is dynamic && m.data != null)
                          ? m.data() as Map<String, dynamic>
                          : <String, dynamic>{};
                      final fullName = md['fullName'] ?? '';
                      final ic = md['icNumber'] ?? md['ic'] ?? '';
                      final age = md['age']?.toString() ?? '';
                      final gender = md['gender'] ?? '';
                      return [
                        '${i + 1}',
                        fullName.toString(),
                        ic.toString(),
                        age.toString(),
                        gender.toString(),
                      ];
                    },
                  ),
                  headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 10,
                  ),
                  cellStyle: const pw.TextStyle(fontSize: 9),
                  headerDecoration: pw.BoxDecoration(color: PdfColors.grey300),
                  border: pw.TableBorder.all(color: PdfColors.grey, width: 0.4),
                  columnWidths: {
                    0: pw.FixedColumnWidth(26),
                    1: const pw.FlexColumnWidth(3),
                    2: const pw.FlexColumnWidth(2),
                    3: pw.FixedColumnWidth(28),
                    4: pw.FixedColumnWidth(40),
                  },
                ),

                pw.SizedBox(height: 6),
              ],
            ),
          ],

          pw.SizedBox(height: 6),

          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Prepared By:',
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 11,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Shelter Manager',
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Generated: ${generatedAt.toLocal().toString().split('.').first}',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey),
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }
}
