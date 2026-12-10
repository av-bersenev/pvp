class_name BuildInfo
extends RefCounted
# Метка сборки «ГГГГ.ММ.ДД-хеш». Обновляется скриптом tools/stamp_build.sh (перед экспортом на iOS/Android,
# где нет .git); при запуске из редактора GameSession.build_stamp() берёт свежий хеш из git.

const STAMP: String = "2026.12.10-c1c989"
