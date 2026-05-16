import 'package:flutter/material.dart';

class PatternLockCustom extends StatefulWidget {
  final int dimension;
  final Color selectedColor;
  final Color notSelectedColor;
  final double pointRadius;
  final ValueChanged<List<int>> onComplete;

  const PatternLockCustom({
    Key? key,
    this.dimension = 3,
    required this.selectedColor,
    required this.notSelectedColor,
    this.pointRadius = 20,
    required this.onComplete,
  }) : super(key: key);

  @override
  State<PatternLockCustom> createState() => _PatternLockCustomState();
}

class _PatternLockCustomState extends State<PatternLockCustom> {
  final List<int> _selected = [];
  bool _tracking = false;

  void _handlePointer(Offset localPosition, double size) {
    final cellSize = size / widget.dimension;

    final col = (localPosition.dx / cellSize).floor();
    final row = (localPosition.dy / cellSize).floor();

    if (col < 0 || row < 0 || col >= widget.dimension || row >= widget.dimension) {
      return;
    }

    final index = row * widget.dimension + col;

    if (!_selected.contains(index)) {
      setState(() {
        _selected.add(index);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest.width;

      return Listener(
        onPointerDown: (e) {
          _tracking = true;
          _handlePointer(e.localPosition, size);
        },
        onPointerMove: (e) {
          if (!_tracking) return;
          _handlePointer(e.localPosition, size);
        },
        onPointerUp: (e) {
          _tracking = false;

          if (_selected.length >= 4) {
            widget.onComplete(List<int>.from(_selected));
          }

          setState(() {
          });
        },
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              for (int i = 0; i < widget.dimension * widget.dimension; i++)
                Positioned(
                  left: (i % widget.dimension) * (size / widget.dimension) +
                      (size / widget.dimension) / 2 -
                      widget.pointRadius,
                  top: (i ~/ widget.dimension) * (size / widget.dimension) +
                      (size / widget.dimension) / 2 -
                      widget.pointRadius,
                  child: Container(
                    width: widget.pointRadius * 2,
                    height: widget.pointRadius * 2,
                    decoration: BoxDecoration(
                      color: _selected.contains(i)
                          ? widget.selectedColor
                          : widget.notSelectedColor,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        _selected.contains(i)
                            ? '${_selected.indexOf(i) + 1}'
                            : '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}
