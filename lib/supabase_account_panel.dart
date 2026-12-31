import 'package:flutter/material.dart';

class SupabaseAccountPanel extends StatelessWidget {
  const SupabaseAccountPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF303030)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.pause_circle_outline, color: Colors.white60, size: 19),
          SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SERVIÇOS ONLINE PAUSADOS',
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900)),
                SizedBox(height: 5),
                Text(
                  'O login comum foi removido. Cadastro, login por e-mail e painel CC não fazem chamadas enquanto o backend estiver pausado.',
                  style: TextStyle(color: Colors.white60, fontSize: 8, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
