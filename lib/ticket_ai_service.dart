import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_ai/firebase_ai.dart';

class TicketResult {
  final String commerce;
  final String date;
  final double total;
  final String categorie;
  final List<Map<String, dynamic>> lignes;
  final double sommeLignes;
  final bool ecart;

  TicketResult({
    required this.commerce,
    required this.date,
    required this.total,
    required this.categorie,
    required this.lignes,
    required this.sommeLignes,
    required this.ecart,
  });
}

class TicketAiService {
  static String lastError = '';

  Future<TicketResult?> analyserTicket(Uint8List imageBytes) async {
    try {
      lastError = '';
      final model = FirebaseAI.googleAI().generativeModel(
        model: 'gemini-2.5-flash',
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
        ),
      );

      final prompt = TextPart(
        'Lis ce ticket de caisse. Reponds UNIQUEMENT en JSON valide: '
            '{"commerce":"nom", "date":"2026-11-24", "total":10.400, "devise":"TND", '
            '"categorie":"courses", "lignes":[{"libelle":"Lait", "montant":8.400}]} '
            'Categories autorisees: courses, restauration, transport, logement, factures, loisirs, autre. '
            'Si tu ne vois pas une valeur, mets "" ou 0. Le total est toujours un nombre, pas une chaine.',
      );

      final response = await model.generateContent([
        Content.multi([prompt, InlineDataPart('image/jpeg', imageBytes)])
      ]);

      String text = response.text ?? '';
      print('=== REPONSE IA BRUTE ===');
      print(text);
      print('========================');
      int debut = text.indexOf('{');
      int fin = text.lastIndexOf('}');
      if (debut != -1 && fin != -1 && fin > debut) {
        text = text.substring(debut, fin + 1);
      }
      text = text.replaceAll('```json', '').replaceAll('```', '').trim();

      final json = jsonDecode(text);

      double parseMontant(dynamic v) {
        if (v == null) return 0;
        if (v is num) return v.toDouble();
        if (v is String) {
          return double.tryParse(v.replaceAll(',', '.').replaceAll(' ', '')) ?? 0;
        }
        return 0;
      }

      double total = parseMontant(json['total']);
      List lignes = json['lignes'] ?? [];
      double somme = 0;
      List<Map<String, dynamic>> lignesClean = [];
      for (var l in lignes) {
        if (l is Map) {
          double m = parseMontant(l['montant']);
          somme += m;
          lignesClean.add({'libelle': l['libelle']?.toString() ?? '', 'montant': m});
        }
      }

      if (total == 0 && somme > 0) total = somme;

      bool ecart = (somme - total).abs() > 0.001;

      return TicketResult(
        commerce: json['commerce']?.toString() ?? '',
        date: json['date']?.toString() ?? '',
        total: total,
        categorie: json['categorie']?.toString() ?? 'courses',
        lignes: lignesClean,
        sommeLignes: somme,
        ecart: ecart,
      );
    } catch (e) {
      lastError = e.toString();
      print('Erreur IA DETAILLEE: $e');
      return null;
    }
  }
}