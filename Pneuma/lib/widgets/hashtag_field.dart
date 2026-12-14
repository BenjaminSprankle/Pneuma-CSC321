import 'dart:async';

import 'package:flutter/material.dart';

import '../models/app_store.dart';
import '../models/feed_search.dart';

class _HashtagChoice {
  const _HashtagChoice(this.suggestion, this.text, this.caret);
  final HashtagSuggestion suggestion;
  final String text;
  final int caret;
}

class HashtagField extends StatefulWidget {
  const HashtagField({
    super.key,
    required this.store,
    required this.controller,
    required this.label,
    required this.hint,
    this.onChanged,
    this.validator,
    this.search = false,
  });
  final AppStore store;
  final TextEditingController controller;
  final String label;
  final String hint;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final bool search;
  @override
  State<HashtagField> createState() => _HashtagFieldState();
}

class _HashtagFieldState extends State<HashtagField> {
  final _focus = FocusNode();
  Timer? _debounce;
  Completer<Iterable<_HashtagChoice>>? _pending;
  @override
  void dispose() {
    _debounce?.cancel();
    if (_pending != null && !_pending!.isCompleted) _pending!.complete([]);
    _focus.dispose();
    super.dispose();
  }

  Future<Iterable<_HashtagChoice>> _options(TextEditingValue value) {
    _debounce?.cancel();
    if (_pending != null && !_pending!.isCompleted) _pending!.complete([]);
    final result = _pending = Completer<Iterable<_HashtagChoice>>();
    final token = HashtagToken.at(value.text, value.selection.baseOffset);
    if (token == null || (widget.search && value.text.trim().isEmpty)) {
      result.complete([]);
      return result.future;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final options = await widget.store.suggestHashtags(token.prefix);
        if (!result.isCompleted) {
          result.complete(
            options.map((option) {
              final (text, caret) = token.select(value.text, option.tag);
              return _HashtagChoice(option, text, caret);
            }),
          );
        }
      } catch (_) {
        if (!result.isCompleted) result.complete([]);
      }
    });
    return result.future;
  }

  void _select(_HashtagChoice option) {
    widget.controller.value = TextEditingValue(
      text: option.text,
      selection: TextSelection.collapsed(offset: option.caret),
    );
    widget.onChanged?.call(option.text);
    if (widget.search) _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return RawAutocomplete<_HashtagChoice>(
        textEditingController: widget.controller,
        focusNode: _focus,
        displayStringForOption: (option) => option.text,
        optionsBuilder: _options,
        onSelected: _select,
        fieldViewBuilder: (context, controller, focus, submit) => TextFormField(
          key: ValueKey(widget.search ? 'feed-search' : 'post-tags'),
          controller: controller,
          focusNode: focus,
          onChanged: widget.onChanged,
          onFieldSubmitted: (_) {
            submit();
            if (widget.search) focus.unfocus();
          },
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            prefixIcon: widget.search ? const Icon(Icons.search) : null,
            suffixIcon: widget.search
                ? IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      controller.clear();
                      widget.onChanged?.call('');
                      focus.unfocus();
                    },
                    icon: const Icon(Icons.close),
                  )
                : null,
          ),
        ),
        optionsViewBuilder: (context, select, options) => Align(
          alignment: Alignment.topLeft,
          child: TextFieldTapRegion(
            child: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                width: constraints.maxWidth,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: options.length,
                    itemBuilder: (context, index) {
                      final option = options.elementAt(index);
                      final highlighted =
                          AutocompleteHighlightedOption.of(context) == index;
                      return ListTile(
                        key: ValueKey(
                          'hashtag-option-${option.suggestion.tag}',
                        ),
                        selected: highlighted,
                        dense: true,
                        title: Text('#${option.suggestion.tag}'),
                        subtitle: Text(option.suggestion.countLabel),
                        onTap: () => select(option),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
