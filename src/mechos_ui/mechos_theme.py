#!/usr/bin/env python3
# MECHOS_REFERENCE_UI_V2_THEME_SOURCE
"""Shared MechOS Reference UI v2 theme source.

Layout-driven MechOS windows (Stream Center, System Tools) use the same
stylesheet and palette as the authored-canvas system surfaces. The runtime
theme written by scripts/mechos-reference-ui-integration.sh always wins. When
that file is absent, the bundled reference-v9.qss keeps source checkouts and
early updates visually correct.
"""
from __future__ import annotations

from pathlib import Path

BACKGROUND = '#03050b'
BACKGROUND_DEEP = '#020611'
SURFACE = '#070c16'
CARD = '#0b1322'
BORDER = '#273659'
BORDER_STRONG = '#355176'
PURPLE = '#b96cff'
BLUE = '#5ee7ff'
MAGENTA = '#b35cff'
TEXT = '#f7f9ff'
MUTED = '#9baac4'
FOCUS = '#a87cff'
SUCCESS = '#53e89f'
DANGER = '#dc3851'
DANGER_TEXT = '#ffb8c1'
RADIUS_CARD = 14
RADIUS_HERO = 18

RUNTIME_THEME = Path('/usr/share/mechos/theme/mechos-ui.qss')
LEGACY_THEME = Path('/usr/share/mechos/theme/reference-v9.qss')
BUNDLED_THEME = Path(__file__).resolve().with_name('reference-v9.qss')

FALLBACK_QSS = f'''
QMainWindow, QDialog {{
  background:{BACKGROUND};
  color:{TEXT};
}}
QWidget {{
  color:{TEXT};
  font-family:"Noto Sans", "Sans Serif";
  font-size:14px;
}}
QLabel {{ background:transparent; }}
QLabel#brand, QLabel#purple, QLabel#scope {{
  color:{PURPLE};
  font-weight:900;
}}
QLabel#title, QLabel#heroTitle, QLabel#surfaceTitle {{
  color:#ffffff;
  font-size:32px;
  font-weight:900;
}}
QLabel#section, QLabel#surfaceSection {{
  color:{BLUE};
  font-size:13px;
  font-weight:900;
}}
QLabel#muted, QLabel#body, QLabel#sub {{
  color:{MUTED};
}}
QFrame#hero {{
  background:qlineargradient(x1:0,y1:0,x2:1,y2:1,stop:0 #07101f,stop:.48 #160d31,stop:1 #082943);
  border:1px solid #7550c4;
  border-radius:{RADIUS_HERO}px;
}}
QFrame#card {{
  background:qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #0a1528,stop:1 {SURFACE});
  border:1px solid {BORDER};
  border-radius:{RADIUS_CARD}px;
}}
QPushButton {{
  color:{TEXT};
  background:qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #101a30,stop:1 #18132d);
  border:1px solid {BORDER_STRONG};
  border-radius:10px;
  min-height:38px;
  padding:8px 15px;
  font-weight:800;
}}
QPushButton:hover {{
  background:#182748;
  border:1px solid #9277ea;
}}
QPushButton:focus {{
  background:#25194d;
  border:2px solid {FOCUS};
}}
QPushButton#primary, QPushButton#action, QPushButton#profile {{
  background:qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #6238c9,stop:.55 #7646da,stop:1 #8f45d2);
  border:1px solid #bb8dff;
  font-weight:900;
}}
QPushButton#danger {{
  background:#34111b;
  border:1px solid #bd4459;
  color:{DANGER_TEXT};
}}
QLineEdit, QComboBox, QPlainTextEdit, QTextEdit {{
  color:{TEXT};
  background:#070e1a;
  border:1px solid #304369;
  border-radius:9px;
  padding:9px;
}}
QLineEdit:focus, QComboBox:focus, QPlainTextEdit:focus, QTextEdit:focus {{
  border:2px solid {FOCUS};
}}
QListWidget {{
  background:#060c16;
  border:1px solid #263758;
  border-radius:10px;
}}
QListWidget::item:selected {{
  background:#25214d;
  color:#ffffff;
}}
QProgressBar {{
  background:#070d17;
  border:1px solid #2e3d5d;
  border-radius:8px;
  text-align:center;
}}
QProgressBar::chunk {{
  border-radius:7px;
  background:qlineargradient(x1:0,y1:0,x2:1,y2:0,stop:0 #2aaeff,stop:.5 #6859ee,stop:1 {MAGENTA});
}}
'''


def reference_qss() -> str:
    """Return the most authoritative MechOS stylesheet available."""

    for path in (RUNTIME_THEME, LEGACY_THEME, BUNDLED_THEME):
        try:
            if path.is_file():
                text = path.read_text(encoding='utf-8')
                if text:
                    return text
        except OSError:
            continue
    return FALLBACK_QSS
