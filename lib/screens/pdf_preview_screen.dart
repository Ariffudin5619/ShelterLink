import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import '../services/occupancy_pdf_service.dart';

class PdfPreviewScreen extends StatelessWidget {
  final Map<String, dynamic> shelterInfo;
  final List<Map<String, Object>> families;
  final String managerName;
  final String reportId;

  const PdfPreviewScreen({
    super.key,
    required this.shelterInfo,
    required this.families,
    required this.managerName,
    required this.reportId,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Preview'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: () async {
              final bytes = await OccupancyPdfService.buildPdf(
                pageFormat: PdfPageFormat.a4,
                shelterInfo: shelterInfo,
                families: families,
                managerName: managerName,
                reportId: reportId,
              );
              await Printing.layoutPdf(onLayout: (_) => bytes);
            },
          ),
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () async {
              final bytes = await OccupancyPdfService.buildPdf(
                pageFormat: PdfPageFormat.a4,
                shelterInfo: shelterInfo,
                families: families,
                managerName: managerName,
                reportId: reportId,
              );
              await Printing.sharePdf(
                bytes: bytes,
                filename:
                    'Shelter_Occupancy_Report_${shelterInfo['name'] ?? 'shelter'}_${DateTime.now().toIso8601String().split('T').first}.pdf',
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: () async {
              final bytes = await OccupancyPdfService.buildPdf(
                pageFormat: PdfPageFormat.a4,
                shelterInfo: shelterInfo,
                families: families,
                managerName: managerName,
                reportId: reportId,
              );
              await Printing.sharePdf(
                bytes: bytes,
                filename:
                    'Shelter_Occupancy_Report_${shelterInfo['name'] ?? 'shelter'}_${DateTime.now().toIso8601String().split('T').first}.pdf',
              );
            },
          ),
        ],
      ),
      body: PdfPreview(
        allowPrinting: false,
        allowSharing: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        build: (PdfPageFormat format) async {
          final bytes = await OccupancyPdfService.buildPdf(
            pageFormat: format,
            shelterInfo: shelterInfo,
            families: families,
            managerName: managerName,
            reportId: reportId,
          );
          return bytes;
        },
        pdfFileName:
            'Shelter_Occupancy_Report_${shelterInfo['name'] ?? 'shelter'}_${DateTime.now().toIso8601String().split('T').first}.pdf',
      ),
    );
  }
}
