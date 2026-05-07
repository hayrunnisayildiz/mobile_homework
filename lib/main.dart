import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:math_expressions/math_expressions.dart';

void main() {
  runApp(const CalculatorApp());
}

class CalculatorApp extends StatelessWidget {
  const CalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFF000000);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: const ColorScheme.dark(
          surface: background,
          background: background,
        ),
      ),
      home: const CalculatorScreen(),
    );
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final ScrollController _exprScroll = ScrollController();

  String _expression = '';
  String _result = '0';
  bool _hasError = false;

  @override
  void dispose() {
    _exprScroll.dispose();
    super.dispose();
  }

  // ---------------------------
  // Expression helpers & eval
  // ---------------------------

  String _toInternalExpression(String displayExpr) {
    return displayExpr
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-');
  }

  String _formatNumber(num value) {
    if (value.isNaN || value.isInfinite) return 'Error';
    final asDouble = value.toDouble();
    final rounded = asDouble.roundToDouble();
    if ((asDouble - rounded).abs() < 1e-12) return rounded.toInt().toString();
    var s = asDouble.toStringAsPrecision(12);
    if (s.contains('e') || s.contains('E')) return asDouble.toString();
    while (s.contains('.') && (s.endsWith('0') || s.endsWith('.'))) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  void _scrollExprToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_exprScroll.hasClients) return;
      _exprScroll.animateTo(
        _exprScroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void _recomputeResult({bool showError = false}) {
    final trimmed = _expression.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _result = '0';
        _hasError = false;
      });
      return;
    }

    try {
      final parser = Parser();
      final expr = parser.parse(_toInternalExpression(trimmed));

      // Evaluate in radians for trig.
      final ctx = ContextModel();
      final value = expr.evaluate(EvaluationType.REAL, ctx);

      setState(() {
        _result = _formatNumber(value);
        _hasError = _result == 'Error';
      });
    } catch (_) {
      setState(() {
        _hasError = true;
        _result = showError ? 'Error' : _result;
      });
    }
  }

  bool _isOperator(String t) => t == '+' || t == '−' || t == '×' || t == '÷' || t == '^';

  bool _endsWithOperatorOrDot() {
    if (_expression.isEmpty) return false;
    final last = _expression.characters.last;
    return _isOperator(last) || last == '.';
  }

  void _appendToken(String token) {
    setState(() {
      if (_hasError && token != 'C') {
        _hasError = false;
        _expression = '';
        _result = '0';
      }

      // Prevent repeated operators (except allowing leading minus).
      if (_isOperator(token)) {
        if (_expression.isEmpty) {
          if (token == '−') _expression = '−';
          return;
        }
        if (_endsWithOperatorOrDot()) {
          _expression = _expression.substring(0, _expression.length - 1) + token;
          return;
        }
      }

      // Prevent multiple decimals in the current number segment.
      if (token == '.') {
        final seg = _currentNumberSegment();
        if (seg.contains('.')) return;
        if (_expression.isEmpty || _isOperator(_expression.characters.last) || _expression.characters.last == '(') {
          _expression += '0';
        }
      }

      // Implicit multiplication: 2( -> 2×(, )sin( -> )×sin(
      if (token.endsWith('(')) {
        if (_expression.isNotEmpty) {
          final last = _expression.characters.last;
          final lastIsDigit = RegExp(r'[0-9]').hasMatch(last);
          if (lastIsDigit || last == ')' || last == '.') {
            _expression += '×';
          }
        }
      }

      // Implicit multiplication: )2 -> )×2
      if (RegExp(r'^[0-9]$').hasMatch(token)) {
        if (_expression.isNotEmpty && _expression.characters.last == ')') {
          _expression += '×';
        }
      }

      _expression += token;
    });

    _scrollExprToEnd();
    _recomputeResult();
  }

  String _currentNumberSegment() {
    if (_expression.isEmpty) return '';
    final s = _expression;
    final idx = math.max(
      s.lastIndexOf('+'),
      math.max(
        s.lastIndexOf('−'),
        math.max(
          s.lastIndexOf('×'),
          math.max(s.lastIndexOf('÷'), math.max(s.lastIndexOf('^'), s.lastIndexOf('('))),
        ),
      ),
    );
    return idx == -1 ? s : s.substring(idx + 1);
  }

  void _backspace() {
    if (_expression.isEmpty) return;
    setState(() {
      if (_hasError) {
        _expression = '';
        _result = '0';
        _hasError = false;
        return;
      }

      // Remove entire function token if cursor is at its end.
      const fnTokens = ['sin(', 'cos(', 'tan(', 'log(', 'sqrt('];
      for (final fn in fnTokens) {
        if (_expression.endsWith(fn)) {
          _expression = _expression.substring(0, _expression.length - fn.length);
          _recomputeResult();
          return;
        }
      }

      _expression = _expression.substring(0, _expression.length - 1);
    });
    _scrollExprToEnd();
    _recomputeResult();
  }

  void _clear() {
    setState(() {
      _expression = '';
      _result = '0';
      _hasError = false;
    });
  }

  void _equals() {
    _recomputeResult(showError: true);
    if (_hasError) return;
    setState(() {
      _expression = _result == 'Error' ? '' : _result;
    });
    _scrollExprToEnd();
  }

  // ---------------------------
  // UI
  // ---------------------------

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = mq.size;
    final pad = mq.padding;

    final isSmall = size.width < 360;
    final spacing = isSmall ? 10.0 : 12.0;
    final radius = 18.0;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, math.max(12, pad.bottom)),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final topH = constraints.maxHeight * 0.35;
              final bottomH = constraints.maxHeight - topH;

              return Column(
                children: [
                  SizedBox(height: topH, child: _buildTopDisplay(context, radius: radius)),
                  SizedBox(height: spacing),
                  SizedBox(
                    height: bottomH - spacing,
                    child: _buildKeypad(
                      context,
                      spacing: spacing,
                      radius: radius,
                      isSmall: isSmall,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTopDisplay(BuildContext context, {required double radius}) {
    final size = MediaQuery.sizeOf(context);
    final titleSize = size.width < 360 ? 16.0 : 18.0;
    final exprSize = size.width < 360 ? 18.0 : 20.0;
    final resultSize = size.width < 360 ? 42.0 : 48.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF000000),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Scientific Calculator',
            style: TextStyle(
              fontSize: titleSize,
              fontWeight: FontWeight.w600,
              color: Colors.white.withOpacity(0.92),
              letterSpacing: 0.2,
            ),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 28,
              child: SingleChildScrollView(
                controller: _exprScroll,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    _expression.isEmpty ? ' ' : _expression,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: exprSize,
                      fontWeight: FontWeight.w500,
                      color: _hasError ? Colors.redAccent : Colors.grey.shade400,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.bottomRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                _result,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: resultSize,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
                maxLines: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad(
    BuildContext context, {
    required double spacing,
    required double radius,
    required bool isSmall,
  }) {
    final h = MediaQuery.sizeOf(context).height;
    final baseFont = isSmall ? 18.0 : 20.0;
    final fnFont = isSmall ? 16.0 : 17.0;
    final buttonHeight = math.max(52.0, (h * 0.60) / 7.4);

    const bgScientific = Color(0xFF445160); // blue gray
    const bgNumber = Color(0xFF1A1A1A); // dark charcoal
    const bgOperator = Color(0xFFFF9800); // orange
    const bgDanger = Color(0xFFE53935); // red
    const bgEquals = Color(0xFF2E7D32); // green

    return Column(
      children: [
        // Scientific row 1
        _row(
          spacing: spacing,
          children: [
            CalculatorButton(
              label: 'sin(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: fnFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('sin('),
            ),
            CalculatorButton(
              label: 'cos(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: fnFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('cos('),
            ),
            CalculatorButton(
              label: 'tan(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: fnFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('tan('),
            ),
            CalculatorButton(
              label: 'log(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: fnFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('log('),
            ),
          ],
        ),
        SizedBox(height: spacing),
        // Scientific row 2
        _row(
          spacing: spacing,
          children: [
            CalculatorButton(
              label: 'sqrt(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: fnFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('sqrt('),
            ),
            CalculatorButton(
              label: '^',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: baseFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('^'),
            ),
            CalculatorButton(
              label: '(',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: baseFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken('('),
            ),
            CalculatorButton(
              label: ')',
              backgroundColor: bgScientific,
              textColor: Colors.white,
              fontSize: baseFont,
              height: buttonHeight,
              radius: radius,
              onTap: () => _appendToken(')'),
            ),
          ],
        ),
        SizedBox(height: spacing),

        // Number & operator grid (4 rows)
        _row(
          spacing: spacing,
          children: [
            _num('7', bgNumber, baseFont, buttonHeight, radius),
            _num('8', bgNumber, baseFont, buttonHeight, radius),
            _num('9', bgNumber, baseFont, buttonHeight, radius),
            _op('÷', bgOperator, baseFont, buttonHeight, radius),
          ],
        ),
        SizedBox(height: spacing),
        _row(
          spacing: spacing,
          children: [
            _num('4', bgNumber, baseFont, buttonHeight, radius),
            _num('5', bgNumber, baseFont, buttonHeight, radius),
            _num('6', bgNumber, baseFont, buttonHeight, radius),
            _op('×', bgOperator, baseFont, buttonHeight, radius),
          ],
        ),
        SizedBox(height: spacing),
        _row(
          spacing: spacing,
          children: [
            _num('1', bgNumber, baseFont, buttonHeight, radius),
            _num('2', bgNumber, baseFont, buttonHeight, radius),
            _num('3', bgNumber, baseFont, buttonHeight, radius),
            _op('−', bgOperator, baseFont, buttonHeight, radius),
          ],
        ),
        SizedBox(height: spacing),
        _row(
          spacing: spacing,
          children: [
            _num('0', bgNumber, baseFont, buttonHeight, radius),
            _num('.', bgNumber, baseFont, buttonHeight, radius),
            CalculatorButton(
              label: '⌫',
              backgroundColor: bgDanger,
              textColor: Colors.white,
              fontSize: baseFont,
              height: buttonHeight,
              radius: radius,
              onTap: _backspace,
              onLongPress: _clear,
            ),
            _op('+', bgOperator, baseFont, buttonHeight, radius),
          ],
        ),
        SizedBox(height: spacing),

        // Bottom row: C and =
        _row(
          spacing: spacing,
          children: [
            Expanded(
              child: CalculatorButton(
                label: 'C',
                backgroundColor: bgDanger,
                textColor: Colors.white,
                fontSize: baseFont,
                height: buttonHeight,
                radius: radius,
                onTap: _clear,
              ),
            ),
            SizedBox(width: spacing),
            Expanded(
              child: CalculatorButton(
                label: '=',
                backgroundColor: bgEquals,
                textColor: Colors.white,
                fontSize: baseFont,
                height: buttonHeight,
                radius: radius,
                onTap: _equals,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row({required double spacing, required List<Widget> children}) {
    return Row(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          Expanded(child: children[i]),
          if (i != children.length - 1) SizedBox(width: spacing),
        ],
      ],
    );
  }

  Widget _num(String label, Color bg, double fontSize, double height, double radius) {
    return CalculatorButton(
      label: label,
      backgroundColor: bg,
      textColor: Colors.white,
      fontSize: fontSize,
      height: height,
      radius: radius,
      onTap: () => _appendToken(label),
    );
  }

  Widget _op(String label, Color bg, double fontSize, double height, double radius) {
    return CalculatorButton(
      label: label,
      backgroundColor: bg,
      textColor: Colors.black,
      fontSize: fontSize,
      height: height,
      radius: radius,
      onTap: () => _appendToken(label),
    );
  }
}

class CalculatorButton extends StatefulWidget {
  const CalculatorButton({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
    required this.height,
    required this.radius,
    required this.fontSize,
    this.onLongPress,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double height;
  final double radius;
  final double fontSize;

  @override
  State<CalculatorButton> createState() => _CalculatorButtonState();
}

class _CalculatorButtonState extends State<CalculatorButton> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final shadow = BoxShadow(
      color: Colors.black.withOpacity(0.55),
      blurRadius: 18,
      offset: const Offset(0, 8),
    );

    return GestureDetector(
      onTapDown: (_) => _setPressed(true),
      onTapCancel: () => _setPressed(false),
      onTapUp: (_) => _setPressed(false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          height: widget.height,
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [shadow],
          ),
          child: Center(
            child: Text(
              widget.label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w700,
                color: widget.textColor,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

