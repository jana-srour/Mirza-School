import 'dart:js_interop';

@JS('MirzaSchoolBranding.apply')
external void _apply(JSString appName);

void apply(String appName) => _apply(appName.toJS);
