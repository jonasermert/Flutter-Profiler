import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A text field that works without Material, an Overlay or a Navigator.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.label,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Shown while the field is empty, and read by assistive technology.
  final String label;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _editable = GlobalKey<EditableTextState>();

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _editable.currentState?.requestKeyboard(),
        child: ListenableBuilder(
          listenable: Listenable.merge([widget.controller, widget.focusNode]),
          builder: (context, editable) => Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(8)),
              border: Border.all(
                color: widget.focusNode.hasFocus
                    ? const Color(0xFFFFFFFF)
                    : const Color(0x62FFFFFF),
                width: 2,
              ),
            ),
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                if (widget.controller.text.isEmpty)
                  ExcludeSemantics(
                    child: Text(
                      widget.label,
                      style: const TextStyle(color: Color(0xB3FFFFFF)),
                    ),
                  ),
                editable!,
              ],
            ),
          ),
          child: MergeSemantics(
            child: Semantics(
              label: widget.label,
              // Without selection controls the field needs no Overlay.
              child: EditableText(
                key: _editable,
                controller: widget.controller,
                focusNode: widget.focusNode,
                style: style,
                cursorColor: const Color(0xFFFFFFFF),
                backgroundCursorColor: const Color(0x62FFFFFF),
                selectionColor: const Color(0x66FFFFFF),
                keyboardAppearance: Brightness.dark,
                textInputAction: TextInputAction.search,
                autocorrect: false,
                enableSuggestions: false,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
