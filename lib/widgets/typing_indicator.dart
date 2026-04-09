import 'package:flutter/material.dart';

class TypingIndicator extends StatelessWidget {
  final List<Map<String, dynamic>> typingUsers;

  const TypingIndicator({super.key, required this.typingUsers});

  @override
  Widget build(BuildContext context) {
    if (typingUsers.isEmpty) return const SizedBox.shrink();

    String text = '';
    if (typingUsers.length == 1) {
      text = '${typingUsers[0]['username']} está escribiendo...';
    } else if (typingUsers.length == 2) {
      text =
          '${typingUsers[0]['username']} y ${typingUsers[1]['username']} están escribiendo...';
    } else {
      text = 'Varias personas están escribiendo...';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _buildTypingAnimation(),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.grey,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingAnimation() {
    return SizedBox(
      width: 30,
      height: 20,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(3, (index) {
          return AnimatedOpacity(
            opacity: 0.5,
            duration: Duration(milliseconds: 500 * (index + 1)),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 4,
              height: 4,
              decoration: const BoxDecoration(
                color: Colors.grey,
                shape: BoxShape.circle,
              ),
            ),
          );
        }),
      ),
    );
  }
}
