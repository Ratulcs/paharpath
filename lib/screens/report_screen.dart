import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../services/place_service.dart';

class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key, this.district});

  // null = all districts
  final String? district;

  static const Map<String, String> _sections = {
    'places': 'Places',
    'waterfalls': 'Waterfalls',
    'foods': 'Traditional Foods',
    'restaurants': 'Restaurants',
    'hotels': 'Hotels and Cottages',
    'vehicles': 'Vehicles',
  };

  Future<List<dynamic>> _fetch(String type) async {
    // limit=1000: the server returns only 5 items by default
    var url = '${PlaceService.baseUrl}/api/$type?page=1&limit=1000';
    if (district != null) url += '&district=$district';
    final res = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw Exception('$type failed (${res.statusCode})');
    }
    return jsonDecode(res.body)['data'] as List<dynamic>;
  }

  Future<Uint8List> _buildPdf(PdfPageFormat format) async {
    final summary = <List<String>>[];
    final details = <pw.Widget>[];
    var total = 0;

    for (final section in _sections.entries) {
      final rows = await _fetch(section.key);
      total += rows.length;
      summary.add([section.value, '${rows.length}']);
      if (rows.isEmpty) continue;

      final isEntry = rows.first['entryFee'] != null;
      details.add(pw.SizedBox(height: 16));
      details.add(pw.Header(level: 1, text: section.value));
      details.add(
        pw.TableHelper.fromTextArray(
          headers: [
            'SL',
            'Name',
            'District',
            'Category',
            isEntry ? 'Entry Fee (BDT)' : 'Price (BDT)',
          ],
          data: [
            for (var i = 0; i < rows.length; i++)
              [
                '${i + 1}',
                '${rows[i]['name']}',
                '${rows[i]['district']}',
                '${rows[i]['category']}',
                '${rows[i][isEntry ? 'entryFee' : 'price']}',
              ],
          ],
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            fontSize: 9,
          ),
          cellStyle: const pw.TextStyle(fontSize: 8),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
          columnWidths: const {
            0: pw.FlexColumnWidth(0.6),
            1: pw.FlexColumnWidth(3),
            2: pw.FlexColumnWidth(1.8),
            3: pw.FlexColumnWidth(1.6),
            4: pw.FlexColumnWidth(1.4),
          },
        ),
      );
    }

    summary.add(['Total', '$total']);
    final now = DateTime.now().toString().substring(0, 16);

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: format,
        maxPages: 100,
        header: (_) => pw.Column(
          children: [
            pw.Text(
              'PaharPath - Smart Travel Report',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text('District: ${district ?? 'All'} | Generated: $now'),
            pw.Divider(),
          ],
        ),
        footer: (c) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text('Page ${c.pageNumber} of ${c.pagesCount}'),
        ),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headers: ['Category', 'Items'],
            data: summary,
          ),
          ...details,
        ],
      ),
    );
    return doc.save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PaharPath Report'),
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: _buildPdf,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        onError: (context, error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not create report: $error'),
          ),
        ),
      ),
    );
  }
}