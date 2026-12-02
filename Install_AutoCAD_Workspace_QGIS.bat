@echo off
title AutoCAD Workspace for QGIS - All-in-One Installer
color 0B

echo ============================================================================
echo   AutoCAD Workspace Plugin for QGIS - Automatic All-in-One Installer
echo ============================================================================
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$profilesRoot = Join-Path $env:APPDATA 'QGIS\QGIS3\profiles';" ^
  "if (-not (Test-Path $profilesRoot)) { New-Item -ItemType Directory -Force -Path (Join-Path $profilesRoot 'default') | Out-Null }" ^
  "$profiles = Get-ChildItem -Path $profilesRoot -Directory;" ^
  "$marker = '###__PAYLOAD_' + 'START__###';" ^
  "$batText = [System.IO.File]::ReadAllText('%~f0');" ^
  "$idx = $batText.LastIndexOf($marker);" ^
  "if ($idx -lt 0) { throw 'Payload marker not found!' }" ^
  "$pyCode = $batText.Substring($idx + $marker.Length).TrimStart(\"`r\", \"`n\");" ^
  "foreach ($prof in $profiles) {" ^
  "  $plugDir = Join-Path $prof.FullName 'python\plugins';" ^
  "  New-Item -ItemType Directory -Force -Path $plugDir | Out-Null;" ^
  "  foreach ($old in @('autocad_lite_tools','autocad_pro_qgis','autocad_ultimate_workspace','autocad_workspace')) {" ^
  "    $oldPath = Join-Path $plugDir $old;" ^
  "    if (Test-Path $oldPath) { Remove-Item -Recurse -Force $oldPath }" ^
  "  }" ^
  "  $target = Join-Path $plugDir 'autocad_workspace';" ^
  "  New-Item -ItemType Directory -Force -Path $target | Out-Null;" ^
  "  $meta = \"[general]`r`nname=AutoCAD Workspace`r`nqgisMinimumVersion=3.16`r`ndescription=Compact AutoCAD Workspace, Live Polygon Center Area (AA), Smooth Circles, Exact Circle Intersections, UTM Units and UCS`r`nversion=8.1`r`nauthor=Usman Gani Shaik(VS)`r`nemail=cad@example.com`r`n\";" ^
  "  [System.IO.File]::WriteAllText((Join-Path $target 'metadata.txt'), $meta, [System.Text.UTF8Encoding]::new($false));" ^
  "  $init = \"def classFactory(iface):`r`n    from .main_plugin import AutoCADWorkspacePlugin`r`n    return AutoCADWorkspacePlugin(iface)`r`n\";" ^
  "  [System.IO.File]::WriteAllText((Join-Path $target '__init__.py'), $init, [System.Text.UTF8Encoding]::new($false));" ^
  "  [System.IO.File]::WriteAllText((Join-Path $target 'main_plugin.py'), $pyCode, [System.Text.UTF8Encoding]::new($false));" ^
  "  $iniDir = Join-Path $prof.FullName 'QGIS';" ^
  "  New-Item -ItemType Directory -Force -Path $iniDir | Out-Null;" ^
  "  $iniFile = Join-Path $iniDir 'QGIS3.ini';" ^
  "  if (Test-Path $iniFile) {" ^
  "    $lines = Get-Content $iniFile;" ^
  "    $out = New-Object System.Collections.Generic.List[string];" ^
  "    $inPlugins = $false; $added = $false;" ^
  "    foreach ($l in $lines) {" ^
  "      if ($l -match '^\[PythonPlugins\]') { $inPlugins = $true; $out.Add($l); $out.Add('autocad_workspace=true'); $added = $true; continue }" ^
  "      if ($l -match '^\[') { $inPlugins = $false }" ^
  "      if ($inPlugins -and $l -match '^autocad_workspace=') { continue }" ^
  "      $out.Add($l)" ^
  "    }" ^
  "    if (-not $added) { $out.Add(''); $out.Add('[PythonPlugins]'); $out.Add('autocad_workspace=true') }" ^
  "    [System.IO.File]::WriteAllLines($iniFile, $out, [System.Text.UTF8Encoding]::new($false));" ^
  "  } else {" ^
  "    [System.IO.File]::WriteAllText($iniFile, \"[PythonPlugins]`r`nautocad_workspace=true`r`n\", [System.Text.UTF8Encoding]::new($false));" ^
  "  }" ^
  "  Write-Host ('Installed & Activated in QGIS Profile: ' + $prof.Name) -ForegroundColor Green;" ^
  "}"

echo.
echo ============================================================================
echo   INSTALLATION COMPLETE! Close and reopen QGIS to launch AutoCAD Workspace.
echo ============================================================================
pause
exit /b

###__PAYLOAD_START__###
import ast
import json
import math
import operator
import sys
import traceback
from qgis.PyQt.QtWidgets import (
    QAction, QDockWidget, QWidget, QVBoxLayout, QHBoxLayout, QScrollArea,
    QTableWidget, QTableWidgetItem, QPushButton, QColorDialog,
    QLabel, QHeaderView, QLineEdit, QDoubleSpinBox, QInputDialog,
    QCompleter, QTextEdit, QToolBar, QApplication, QComboBox, QMenu
)
from qgis.PyQt.QtCore import Qt, QTimer, QObject, QEvent, QPoint
from qgis.core import (
    QgsProject, QgsVectorLayer, QgsSnappingConfig, QgsTolerance,
    QgsFeature, QgsGeometry, QgsPointXY, QgsWkbTypes,
    QgsSimpleLineSymbolLayer, QgsSimpleFillSymbolLayer,
    QgsSymbol, QgsRuleBasedRenderer
)
from qgis.gui import QgsMapToolEmitPoint, QgsRubberBand, QgsVertexMarker
from qgis.PyQt.QtGui import QColor, QCursor

try:
    from qgis.PyQt import sip
except ImportError:
    sip = None


CREDIT_TEXT = "By Usman Gani Shaik(VS)"
CIRCLE_SEGMENTS = 240
GUNTER_TO_METRIC_LINKS_FACTOR = 1.00584
METRIC_LINK_TO_METRES = 0.20

ENABLED_TOOLBAR_KEYS = {
    "advanced digitizing toolbar",
    "attributes toolbar",
    "autocad mode",
    "data source manager toolbar",
    "digitizing toolbar",
    "map navigation toolbar",
    "project toolbar",
    "selection toolbar",
    "snapping toolbar",
    "vector toolbar",
    "cadtoolbar",
    "autocadmodemasterbar",
    "madvanceddigitizingtoolbar",
    "mattributestoolbar",
    "mdatasourcemanagertoolbar",
    "mdigitizingtoolbar",
    "mmapnavtoolbar",
    "mprojecttoolbar",
    "mselectiontoolbar",
    "msnappingtoolbar",
    "mvectortoolbar",
}


def is_qt_alive(obj):
    if obj is None:
        return False
    if sip is not None:
        try:
            return not sip.isdeleted(obj)
        except Exception:
            return False
    return True


_SAFE_OPERATORS = {
    ast.Add: operator.add,
    ast.Sub: operator.sub,
    ast.Mult: operator.mul,
    ast.Div: operator.truediv,
    ast.FloorDiv: operator.floordiv,
    ast.Mod: operator.mod,
    ast.Pow: operator.pow,
    ast.USub: operator.neg,
    ast.UAdd: operator.pos,
}


def eval_math_expr(expr_str):
    """Safely evaluates arithmetic expressions (+, -, *, /, parentheses)."""
    if expr_str is None:
        raise ValueError("Empty input")
    cleaned = str(expr_str).strip().replace("°", "").replace("×", "*").replace("÷", "/")
    if not cleaned:
        raise ValueError("Empty input")

    def _eval_node(node):
        if isinstance(node, ast.Expression):
            return _eval_node(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            return float(node.value)
        if hasattr(ast, "Num") and isinstance(node, ast.Num):
            return float(node.n)
        if isinstance(node, ast.BinOp) and type(node.op) in _SAFE_OPERATORS:
            left = _eval_node(node.left)
            right = _eval_node(node.right)
            if isinstance(node.op, (ast.Div, ast.FloorDiv, ast.Mod)) and right == 0:
                raise ValueError("Division by zero")
            return float(_SAFE_OPERATORS[type(node.op)](left, right))
        if isinstance(node, ast.UnaryOp) and type(node.op) in _SAFE_OPERATORS:
            return float(_SAFE_OPERATORS[type(node.op)](_eval_node(node.operand)))
        raise ValueError(f"Unsupported expression: {expr_str}")

    tree = ast.parse(cleaned, mode="eval")
    result = _eval_node(tree)
    if math.isnan(result) or math.isinf(result):
        raise ValueError("Result out of range")
    return result


def gunter_to_metric_links(gunter_val):
    """Converts Gunter Links to Metric Links (Gunter Links * 1.00584)."""
    return float(gunter_val) * GUNTER_TO_METRIC_LINKS_FACTOR


SURVEY_UNITS = {
    "Metres (m)": {"factor_to_m": 1.0, "short": "m"},
    "Gunter Links (lk)": {"factor_to_m": GUNTER_TO_METRIC_LINKS_FACTOR * METRIC_LINK_TO_METRES, "short": "lk"},
    "Metric Links (mlk)": {"factor_to_m": METRIC_LINK_TO_METRES, "short": "mlk"},
    "Feet (ft)": {"factor_to_m": 0.3048, "short": "ft"},
}

ISO_LINETYPES = {
    "Continuous (Solid)": None,
    "ISO Long-Dash Triple-Dot": [12.0, 2.0, 0.8, 2.0, 0.8, 2.0, 0.8, 2.0],
    "ISO Dash": [8.0, 3.0],
    "ISO Dash Space": [8.0, 8.0],
    "ISO Dot": [0.8, 2.5],
    "Center (Long-Short)": [12.0, 2.5, 2.5, 2.5],
    "Hidden (Dashed)": [4.0, 2.0],
}


def _get_layer_style_map(layer):
    if not isinstance(layer, QgsVectorLayer):
        return {}
    raw = layer.customProperty("acad_feature_styles", "{}")
    try:
        data = json.loads(raw) if raw else {}
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_layer_style_map(layer, style_map):
    if isinstance(layer, QgsVectorLayer):
        layer.setCustomProperty("acad_feature_styles", json.dumps(style_map))


def _build_symbol(layer, ltype_name, color_hex, width_val):
    sym = QgsSymbol.defaultSymbol(layer.geometryType())
    if not sym:
        return None
    qcol = QColor(color_hex) if color_hex else QColor("#ffffff")
    sym.setColor(qcol)
    if hasattr(sym, "setWidth"):
        sym.setWidth(width_val)

    pattern = ISO_LINETYPES.get(ltype_name, None)
    for i in range(sym.symbolLayerCount()):
        sl = sym.symbolLayer(i)
        if isinstance(sl, QgsSimpleLineSymbolLayer):
            sl.setColor(qcol)
            sl.setWidth(width_val)
            if pattern is None:
                sl.setUseCustomDashPattern(False)
                sl.setPenStyle(Qt.SolidLine)
            else:
                sl.setUseCustomDashPattern(True)
                sl.setCustomDashVector(pattern)
        elif isinstance(sl, QgsSimpleFillSymbolLayer):
            sl.setStrokeColor(qcol)
            sl.setStrokeWidth(width_val)
            sl.setFillColor(QColor(qcol.red(), qcol.green(), qcol.blue(), 45))
            if pattern is None:
                sl.setStrokeStyle(Qt.SolidLine)
            else:
                sl.setStrokeStyle(
                    Qt.DashDotDotLine if "Triple" in ltype_name else (Qt.DotLine if "Dot" in ltype_name else Qt.DashLine)
                )
    return sym


def rebuild_schema_free_renderer(layer, iface=None):
    """Rule-Based Renderer using '$id IN (...)' from layer.customProperty (Zero OGR errors)."""
    if not isinstance(layer, QgsVectorLayer):
        return

    base_color = layer.customProperty("acad_base_color", "#ffffff")
    base_width = float(layer.customProperty("acad_base_width", 0.46))
    style_map = _get_layer_style_map(layer)

    groups = {}
    styled_fids = []
    for fid_str, info in style_map.items():
        try:
            fid_int = int(fid_str)
        except ValueError:
            continue
        lt = info.get("ltype", "Continuous (Solid)")
        col = info.get("color", base_color)
        groups.setdefault((lt, col), []).append(str(fid_int))
        styled_fids.append(str(fid_int))

    root_rule = QgsRuleBasedRenderer.Rule(None)

    for (lt, col), fid_list in groups.items():
        sym = _build_symbol(layer, lt, col, base_width)
        if sym and fid_list:
            expr = f"$id IN ({','.join(fid_list)})"
            rule = QgsRuleBasedRenderer.Rule(sym, 0, 0, expr, f"{lt} ({col})")
            root_rule.appendChild(rule)

    default_sym = _build_symbol(layer, "Continuous (Solid)", base_color, base_width)
    if default_sym:
        else_expr = f"$id NOT IN ({','.join(styled_fids)})" if styled_fids else ""
        default_rule = QgsRuleBasedRenderer.Rule(default_sym, 0, 0, else_expr, "Default")
        root_rule.appendChild(default_rule)

    layer.setRenderer(QgsRuleBasedRenderer(root_rule))
    layer.triggerRepaint()
    if iface and iface.layerTreeView():
        iface.layerTreeView().refreshLayerSymbology(layer.id())


def apply_style_to_selected_or_layer(layer, ltype_name=None, color_hex=None, iface=None):
    """Updates ONLY selected feature IDs if selected, otherwise updates layer defaults."""
    if not isinstance(layer, QgsVectorLayer):
        return 0

    selected_ids = layer.selectedFeatureIds()
    style_map = _get_layer_style_map(layer)
    base_color = layer.customProperty("acad_base_color", "#ffffff")

    if selected_ids:
        for fid in selected_ids:
            key = str(fid)
            entry = style_map.get(key, {"ltype": "Continuous (Solid)", "color": base_color})
            if ltype_name is not None:
                entry["ltype"] = ltype_name
            if color_hex is not None:
                entry["color"] = color_hex
            style_map[key] = entry
        _save_layer_style_map(layer, style_map)
        rebuild_schema_free_renderer(layer, iface)
        return len(selected_ids)
    else:
        if color_hex is not None:
            layer.setCustomProperty("acad_base_color", color_hex)
        if ltype_name is not None:
            layer.setCustomProperty("acad_base_ltype", ltype_name)
        rebuild_schema_free_renderer(layer, iface)
        return 0


def _circle_from_polyline_pts(pts):
    """If a polyline forms a closed smooth loop, returns (center_QgsPointXY, radius) or None."""
    if not pts or len(pts) < 24:
        return None
    if pts[0].distance(pts[-1]) > 1e-4:
        return None
    n = len(pts) - 1
    cx = sum(p.x() for p in pts[:-1]) / n
    cy = sum(p.y() for p in pts[:-1]) / n
    center = QgsPointXY(cx, cy)
    radii = [center.distance(p) for p in pts[:-1]]
    avg_r = sum(radii) / n
    if avg_r <= 1e-6:
        return None
    max_dev = max(abs(r - avg_r) for r in radii)
    if max_dev / avg_r < 0.025:
        return center, avg_r
    return None


def _circle_circle_intersections(c1, r1, c2, r2):
    """Returns exact 2D intersection points (list of QgsPointXY) between two circles."""
    dx = c2.x() - c1.x()
    dy = c2.y() - c1.y()
    d = math.hypot(dx, dy)
    if d <= 1e-9 or d > r1 + r2 + 1e-9 or d < abs(r1 - r2) - 1e-9:
        return []
    a = (r1 * r1 - r2 * r2 + d * d) / (2.0 * d)
    h2 = max(0.0, r1 * r1 - a * a)
    h = math.sqrt(h2)
    xm = c1.x() + a * dx / d
    ym = c1.y() + a * dy / d
    rx = -dy * (h / d)
    ry = dx * (h / d)
    p_a = QgsPointXY(xm + rx, ym + ry)
    p_b = QgsPointXY(xm - rx, ym - ry)
    if p_a.distance(p_b) <= 1e-7:
        return [p_a]
    return [p_a, p_b]


class LiveAreaCenterLabel(QLabel):
    """Overlay label centered inside the polygon during AA (AREA) selection."""
    def __init__(self, parent_canvas):
        super().__init__(parent_canvas)
        self.setAttribute(Qt.WA_TransparentForMouseEvents, True)
        self.setAlignment(Qt.AlignCenter)
        self.setStyleSheet("""
            QLabel {
                background-color: rgba(13, 27, 42, 225);
                color: #00ffff;
                border: 1px solid #00a8ff;
                border-radius: 4px;
                padding: 4px 8px;
                font-family: Consolas, monospace;
                font-size: 11px;
                font-weight: bold;
            }
        """)
        self.hide()

    def update_center_text(self, canvas, center_map_pt, html_text):
        try:
            if not is_qt_alive(self) or not is_qt_alive(canvas):
                return
            self.setText(html_text)
            self.adjustSize()
            px = canvas.getCoordinateTransform().transform(center_map_pt)
            x = int(px.x() - self.width() / 2.0)
            y = int(px.y() - self.height() / 2.0)
            self.move(x, y)
            self.show()
            self.raise_()
        except Exception:
            pass


class AutoSelectLineEdit(QLineEdit):
    """QLineEdit that always selects all text on focus/click so Backspace is never needed."""
    def focusInEvent(self, event):
        super().focusInEvent(event)
        QTimer.singleShot(0, self.selectAll)

    def mousePressEvent(self, event):
        super().mousePressEvent(event)
        self.selectAll()


class DynamicInputBox(QWidget):
    """Compact floating AutoCAD Dynamic Input widget with auto-selected expression cells."""
    def __init__(self, parent_canvas, plugin):
        super().__init__(parent_canvas)
        self.plugin = plugin
        self.user_editing = [False, False, False]

        self.setStyleSheet("""
            QWidget {
                background-color: #1b222c;
                border: 1px solid #00a8ff;
                border-radius: 2px;
                font-family: Consolas, monospace;
                font-size: 10px;
            }
            QLabel {
                color: #9cdcfe;
                border: none;
                font-weight: bold;
                font-size: 10px;
            }
            QLineEdit {
                background-color: #0d1117;
                color: #00ffff;
                border: 1px solid #007acc;
                padding: 1px 3px;
                font-weight: bold;
                font-size: 10px;
                min-width: 48px;
                max-width: 68px;
                selection-background-color: #007acc;
                selection-color: #ffffff;
            }
            QLineEdit:focus {
                background-color: #002b49;
                border: 1px solid #00ffff;
                color: #ffffff;
                selection-background-color: #00a8ff;
                selection-color: #000000;
            }
        """)

        layout = QHBoxLayout(self)
        layout.setContentsMargins(4, 2, 4, 2)
        layout.setSpacing(3)

        self.lbl1 = QLabel("Len:")
        self.edit1 = AutoSelectLineEdit()

        self.lbl2 = QLabel("Ang:")
        self.edit2 = AutoSelectLineEdit()

        self.lbl3 = QLabel("Y:")
        self.edit3 = AutoSelectLineEdit()

        self.lbl_conv = QLabel("")
        self.lbl_conv.setStyleSheet("color: #48bb78; font-weight: bold; font-size: 10px; border: none;")

        self.labels = [self.lbl1, self.lbl2, self.lbl3]
        self.edits = [self.edit1, self.edit2, self.edit3]

        for idx, (lbl, ed) in enumerate(zip(self.labels, self.edits)):
            layout.addWidget(lbl)
            layout.addWidget(ed)
            ed.textEdited.connect(lambda _, i=idx: self._mark_edited(i))
            ed.returnPressed.connect(self._submit_values)
            ed.installEventFilter(self)

        layout.addWidget(self.lbl_conv)
        self.lbl_conv.hide()
        self.lbl3.hide()
        self.edit3.hide()
        self.hide()

    def _mark_edited(self, idx):
        self.user_editing[idx] = True
        if idx == 0 and self.plugin.active_unit != "Metres (m)":
            try:
                val_u = eval_math_expr(self.edit1.text())
                val_m = self.plugin.to_utm_metres(val_u)
                self.lbl_conv.setText(f"= {val_m:.4f} m")
                self.lbl_conv.show()
                self.adjustSize()
            except Exception:
                pass

    def _resolve_cell_text(self, edit_widget):
        raw = edit_widget.text().strip()
        if not raw:
            return ""
        try:
            val = eval_math_expr(raw)
            formatted = f"{val:.6f}".rstrip("0").rstrip(".")
            edit_widget.setText(formatted)
            return formatted
        except Exception:
            return raw

    def eventFilter(self, obj, event):
        try:
            if event.type() == QEvent.KeyPress:
                if event.key() == Qt.Key_Escape:
                    if is_qt_alive(self.plugin.current_tool) and self.plugin.current_tool.on_esc_finish_cb:
                        self.plugin.current_tool.on_esc_finish_cb()
                    else:
                        self.plugin.reset_interactive_state()
                        self.plugin.log("*Cancel*")
                    return True
                if event.key() == Qt.Key_Tab and obj in self.edits:
                    self._resolve_cell_text(obj)
                    visible_edits = [e for e in self.edits if e.isVisible()]
                    if visible_edits:
                        cur_i = visible_edits.index(obj)
                        nxt = visible_edits[(cur_i + 1) % len(visible_edits)]
                        nxt.setFocus()
                        nxt.selectAll()
                        return True
        except Exception:
            pass
        return super().eventFilter(obj, event)

    def _submit_values(self):
        try:
            if is_qt_alive(self.plugin.current_tool):
                v1 = self._resolve_cell_text(self.edit1)
                v2 = self._resolve_cell_text(self.edit2) if self.edit2.isVisible() else ""
                v3 = self._resolve_cell_text(self.edit3) if self.edit3.isVisible() else ""
                self.user_editing = [False, False, False]
                self.plugin.current_tool.apply_cell_values(v1, v2, v3)
        except Exception as e:
            self.plugin.log(f"Input notice: {e}")

    def configure_fields(self, label1, show_second=True, label2="Ang:", show_third=False, label3="Y:", auto_focus=True):
        if not is_qt_alive(self):
            return
        self.lbl1.setText(label1)
        self.lbl2.setText(label2)
        self.lbl3.setText(label3)

        self.lbl2.setVisible(show_second)
        self.edit2.setVisible(show_second)
        self.lbl3.setVisible(show_third)
        self.edit3.setVisible(show_third)
        self.lbl_conv.hide()

        self.user_editing = [False, False, False]
        for ed in self.edits:
            ed.clear()

        if auto_focus:
            QTimer.singleShot(0, self._focus_and_select_first)

    def _focus_and_select_first(self):
        if is_qt_alive(self) and self.isVisible() and is_qt_alive(self.edit1):
            self.edit1.setFocus()
            self.edit1.selectAll()

    def update_live(self, val1_str, val2_str="", val3_str="", auto_focus=True, metres_note=""):
        try:
            if not is_qt_alive(self) or not is_qt_alive(self.parent()):
                return
            vals = [val1_str, val2_str, val3_str]
            for i, ed in enumerate(self.edits):
                if ed.isVisible() and not self.user_editing[i]:
                    ed.setText(vals[i])
                    if ed.hasFocus():
                        ed.selectAll()

            if metres_note and not self.user_editing[0]:
                self.lbl_conv.setText(metres_note)
                self.lbl_conv.show()
            elif not metres_note and not self.user_editing[0]:
                self.lbl_conv.hide()

            self.adjustSize()
            global_pos = QCursor().pos()
            pos = self.parent().mapFromGlobal(global_pos)
            self.move(pos + QPoint(14, 14))
            self.show()

            if auto_focus:
                if not any(ed.hasFocus() for ed in self.edits):
                    self.edit1.setFocus()
                    self.edit1.selectAll()
                else:
                    for i, ed in enumerate(self.edits):
                        if ed.hasFocus() and not self.user_editing[i]:
                            ed.selectAll()
        except Exception:
            pass

    def hide_hud(self):
        try:
            if not is_qt_alive(self):
                return
            self.user_editing = [False, False, False]
            self.lbl_conv.hide()
            self.hide()
        except Exception:
            pass


class GlobalCADFilter(QObject):
    """
    Global Event Filter when AutoCAD Workspace is ON:
    1. Right-Click during LINE drawing immediately finishes & saves without a menu.
    2. Right-Click on the map canvas otherwise opens the AutoCAD Context Menu.
    3. Enter / Return / ESC during AREA (AA) finishes & logs area to Command Bar.
    4. Spacebar / Enter when idle repeats the last command.
    """
    def __init__(self, plugin):
        super().__init__()
        self.plugin = plugin

    def _handle_right_click(self):
        if is_qt_alive(self.plugin.current_tool) and self.plugin.draw_mode == "LINE" and len(self.plugin.temp_points) >= 1:
            self.plugin._draw_finish_and_save()
            return True
        self.plugin.show_autocad_context_menu(QCursor().pos())
        return True

    def eventFilter(self, obj, event):
        try:
            if not self.plugin.acad_mode_active:
                return False

            if event.type() == QEvent.MouseButtonRelease and event.button() == Qt.RightButton:
                canvas = self.plugin.canvas
                if is_qt_alive(canvas) and (obj is canvas or obj is canvas.viewport()):
                    return self._handle_right_click()

            if event.type() == QEvent.ContextMenu:
                canvas = self.plugin.canvas
                if is_qt_alive(canvas) and (obj is canvas or obj is canvas.viewport()):
                    return self._handle_right_click()

            if event.type() == QEvent.KeyPress:
                focus_w = QApplication.focusWidget()
                key = event.key()
                text = event.text()
                modifiers = event.modifiers()

                if modifiers & (Qt.ControlModifier | Qt.AltModifier):
                    return False

                if key == Qt.Key_F8:
                    self.plugin.cmd_ortho()
                    return True

                if key == Qt.Key_F3:
                    self.plugin.cmd_osnap()
                    return True

                if self.plugin.ucs_awaiting_first_point and key in (Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space):
                    self.plugin.cmd_ucs_world()
                    return True

                if self.plugin.ucs_awaiting_second_point and key in (Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space):
                    if not any(self.plugin.hud.user_editing):
                        self.plugin._ucs_finish_early()
                        return True

                if is_qt_alive(self.plugin.current_tool):
                    if self.plugin.draw_mode == "AREA" and key in (Qt.Key_Return, Qt.Key_Enter):
                        self.plugin._area_finish_and_report()
                        return True

                    if key == Qt.Key_Escape:
                        if self.plugin.current_tool.on_esc_finish_cb:
                            self.plugin.current_tool.on_esc_finish_cb()
                        else:
                            self.plugin.reset_interactive_state()
                            self.plugin.log("*Cancel*")
                        return True

                if isinstance(focus_w, (QLineEdit, QTextEdit, QDoubleSpinBox)):
                    return False

                cmd_dock = self.plugin.cmd_dock
                if not is_qt_alive(cmd_dock):
                    return False

                if key == Qt.Key_Escape:
                    cmd_dock.input.clear()
                    self.plugin.reset_interactive_state()
                    self.plugin.log("*Cancel*")
                    return True

                if key == Qt.Key_Backspace:
                    cur = cmd_dock.input.text()
                    if cur:
                        cmd_dock.input.setText(cur[:-1])
                        return True

                if key in (Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter):
                    cmd_dock.execute_input()
                    return True

                if text and text.isalnum():
                    cmd_dock.input.setText(cmd_dock.input.text() + text.upper())
                    return True
        except Exception:
            pass
        return False


class InteractiveCADMapTool(QgsMapToolEmitPoint):
    """
    Crash-safe Map Tool with:
    - Exact Circle-Circle Intersection snap within half a link (0.5 link)
    - OSNAP + Strict Ortho ON/OFF + 3-Cell Dynamic Input Box
    """
    def __init__(self, plugin, on_click_cb, on_move_cb=None, on_cells_cb=None, on_esc_finish_cb=None, use_ucs_ortho=False):
        super().__init__(plugin.canvas)
        self.plugin = plugin
        self.canvas = plugin.canvas
        self.on_click_cb = on_click_cb
        self.on_move_cb = on_move_cb
        self.on_cells_cb = on_cells_cb
        self.on_esc_finish_cb = on_esc_finish_cb
        self.use_ucs_ortho = use_ucs_ortho
        self.last_pt = None
        self.setCursor(Qt.CrossCursor)

        self.snap_marker = QgsVertexMarker(self.canvas)
        self.snap_marker.setColor(QColor("#00ff00"))
        self.snap_marker.setIconSize(10)
        self.snap_marker.setIconType(QgsVertexMarker.ICON_BOX)
        self.snap_marker.setPenWidth(2)
        self.snap_marker.hide()

    def _safe_show_marker(self, pt, icon_type, color_hex):
        try:
            if is_qt_alive(self.snap_marker):
                self.snap_marker.setCenter(pt)
                self.snap_marker.setIconType(icon_type)
                self.snap_marker.setColor(QColor(color_hex))
                self.snap_marker.show()
        except Exception:
            pass

    def _safe_hide_marker(self):
        try:
            if is_qt_alive(self.snap_marker):
                self.snap_marker.hide()
        except Exception:
            pass

    def _collect_all_circles(self):
        """Gathers circles (center, radius) from all line vector layers and active preview circle."""
        circles = []
        try:
            for lyr in QgsProject.instance().mapLayers().values():
                if isinstance(lyr, QgsVectorLayer) and lyr.geometryType() == QgsWkbTypes.LineGeometry:
                    for feat in lyr.getFeatures():
                        geom = feat.geometry()
                        if not geom or geom.isEmpty():
                            continue
                        if geom.isMultipart():
                            for part in geom.asMultiPolyline():
                                c_info = _circle_from_polyline_pts(part)
                                if c_info:
                                    circles.append(c_info)
                        else:
                            c_info = _circle_from_polyline_pts(geom.asPolyline())
                            if c_info:
                                circles.append(c_info)
        except Exception:
            pass

        if self.plugin.active_circle_preview is not None:
            circles.append(self.plugin.active_circle_preview)
        return circles

    def _snap_to_circle_intersection(self, raw_pt):
        """
        Finds exact circle-circle intersection points and snaps automatically
        when raw_pt is within half a link (0.5 link in UTM metres).
        """
        half_link_m = 0.5 * self.plugin.get_unit_info()["factor_to_m"]
        circles = self._collect_all_circles()
        best_pt = None
        best_dist = half_link_m

        n = len(circles)
        for i in range(n):
            c1, r1 = circles[i]
            for j in range(i + 1, n):
                c2, r2 = circles[j]
                for ip in _circle_circle_intersections(c1, r1, c2, r2):
                    d = raw_pt.distance(ip)
                    if d <= best_dist:
                        best_dist = d
                        best_pt = ip

        return best_pt

    def get_constrained_point(self, pos):
        raw_pt = self.toMapCoordinates(pos)

        # 1. Priority: Exact Circle-Circle Intersection within half a link
        inter_pt = self._snap_to_circle_intersection(raw_pt)
        if inter_pt is not None:
            self._safe_show_marker(inter_pt, QgsVertexMarker.ICON_X, "#00ffff")
            return inter_pt

        # 2. QGIS OSNAP
        try:
            if QgsProject.instance().snappingConfig().enabled():
                snap_utils = self.canvas.snappingUtils()
                try:
                    match = snap_utils.snapToMap(pos)
                except TypeError:
                    match = snap_utils.snapToMap(raw_pt)

                if match and match.isValid():
                    snapped_pt = match.point()
                    if hasattr(match, "hasVertex") and match.hasVertex():
                        self._safe_show_marker(snapped_pt, QgsVertexMarker.ICON_BOX, "#00ff00")
                    elif hasattr(match, "hasMiddleSegment") and match.hasMiddleSegment():
                        self._safe_show_marker(snapped_pt, QgsVertexMarker.ICON_X, "#00ffff")
                    else:
                        self._safe_show_marker(snapped_pt, QgsVertexMarker.ICON_CROSS, "#ffff00")
                    return snapped_pt
        except Exception:
            pass

        self._safe_hide_marker()

        # 3. Ortho Lock
        if self.use_ucs_ortho and self.plugin.ortho_mode and len(self.plugin.temp_points) >= 1:
            base_pt = self.plugin.temp_points[-1]
            dx = raw_pt.x() - base_pt.x()
            dy = raw_pt.y() - base_pt.y()
            dist = math.hypot(dx, dy)
            if dist > 0:
                world_ang = math.degrees(math.atan2(dy, dx))
                ucs_ang = (world_ang - self.plugin.ucs_angle_deg) % 360.0
                quad_ucs_ang = round(ucs_ang / 90.0) * 90.0
                locked_world_rad = math.radians(quad_ucs_ang + self.plugin.ucs_angle_deg)
                snapped_quad_pt = QgsPointXY(
                    base_pt.x() + dist * math.cos(locked_world_rad),
                    base_pt.y() + dist * math.sin(locked_world_rad)
                )
                self._safe_show_marker(snapped_quad_pt, QgsVertexMarker.ICON_CROSS, "#ff00ff")
                return snapped_quad_pt

        return raw_pt

    def apply_cell_values(self, v1_str, v2_str, v3_str=""):
        try:
            if self.on_cells_cb:
                self.on_cells_cb(v1_str, v2_str, v3_str, self.last_pt)
            elif self.on_esc_finish_cb:
                self.on_esc_finish_cb()
        except Exception as e:
            self.plugin.log(f"Notice: {e}")

    def canvasReleaseEvent(self, event):
        try:
            if event.button() == Qt.RightButton:
                return
            pt = self.get_constrained_point(event.pos())
            self.last_pt = pt
            if self.on_click_cb:
                self.on_click_cb(pt, event.button())
        except Exception as e:
            self.plugin.log(f"Notice: {e}")

    def canvasMoveEvent(self, event):
        try:
            pt = self.get_constrained_point(event.pos())
            self.last_pt = pt
            if self.on_move_cb:
                self.on_move_cb(pt)
        except Exception:
            pass

    def deactivate(self):
        try:
            if is_qt_alive(self.snap_marker) and is_qt_alive(self.canvas) and self.canvas.scene():
                self.canvas.scene().removeItem(self.snap_marker)
        except Exception:
            pass
        self.snap_marker = None
        if is_qt_alive(self.plugin.hud):
            self.plugin.hud.hide_hud()
        try:
            super().deactivate()
        except Exception:
            pass


class AutoCADWorkspacePlugin:
    def __init__(self, iface):
        self.iface = iface
        self.canvas = iface.mapCanvas()
        self.hud = DynamicInputBox(self.canvas, self)
        self.area_center_lbl = LiveAreaCenterLabel(self.canvas)
        self.layer_dock = None
        self.cmd_dock = None
        self.command_bar_dock = None
        self.status_credit_lbl = None
        self.previous_layer_vis = {}
        self.acad_mode_active = False
        self.last_command = "L"
        self.recent_commands = ["L", "PL", "C", "AA", "PO", "UCS"]
        self.current_tool = None
        self.rubber_band = None
        self.secondary_band = None
        self.temp_points = []
        self.target_cad_layer = None
        self.po_origin = QgsPointXY(0.0, 0.0)
        self.draw_mode = "LINE"
        self.active_linetype = "Continuous (Solid)"
        self.active_color_hex = "#ffffff"
        self.active_unit = "Metres (m)"
        self.active_circle_preview = None

        # Ortho & UCS State
        self.ortho_mode = True
        self.ucs_active = False
        self.ucs_origin = QgsPointXY(0.0, 0.0)
        self.ucs_angle_deg = 0.0
        self.ucs_awaiting_first_point = False
        self.ucs_awaiting_second_point = False
        self.ucs_x_band = None
        self.ucs_y_band = None

        self._orig_excepthook = sys.excepthook
        self.global_filter = GlobalCADFilter(self)
        self.tb_master = self.iface.addToolBar("AutoCAD Mode")
        self.tb_master.setObjectName("AutoCADModeMasterBar")

    def _silent_excepthook(self, exc_type, exc_value, exc_tb):
        tb_str = "".join(traceback.format_exception(exc_type, exc_value, exc_tb))
        if "autocad_workspace" in tb_str:
            self.log(f"Handled: {exc_value}")
            return
        if self._orig_excepthook:
            self._orig_excepthook(exc_type, exc_value, exc_tb)

    def _is_mandatory_toolbar(self, tb):
        obj_name = (tb.objectName() or "").strip().lower()
        win_title = (tb.windowTitle() or "").strip().lower()
        return (obj_name in ENABLED_TOOLBAR_KEYS) or (win_title in ENABLED_TOOLBAR_KEYS)

    def apply_screenshot_toolbar_state(self, enforce_strict=False):
        """Enables ticked toolbars from user's screenshot without overriding later manual ticks."""
        mw = self.iface.mainWindow()
        if not is_qt_alive(mw):
            return

        for tb in mw.findChildren(QToolBar):
            if not is_qt_alive(tb):
                continue
            if self._is_mandatory_toolbar(tb):
                if not tb.isVisible():
                    tb.setVisible(True)
            elif enforce_strict and tb.isVisible():
                tb.setVisible(False)

    def show_autocad_context_menu(self, global_pos):
        if not self.acad_mode_active:
            return

        menu = QMenu(self.canvas)
        menu.setStyleSheet("""
            QMenu {
                background-color: #252526;
                color: #f1f1f1;
                border: 1px solid #00a8ff;
                font-family: Segoe UI, Consolas, sans-serif;
                font-size: 11px;
                padding: 3px 0px;
            }
            QMenu::item {
                padding: 4px 18px 4px 10px;
            }
            QMenu::item:selected {
                background-color: #007acc;
                color: #ffffff;
            }
            QMenu::separator {
                height: 1px;
                background: #3e3e42;
                margin: 3px 6px;
            }
        """)

        if is_qt_alive(self.current_tool):
            if self.draw_mode == "AREA" and len(self.temp_points) >= 1:
                if len(self.temp_points) >= 3:
                    act_calc = menu.addAction("✔ Enter / Finish Area (Enter)")
                    act_calc.triggered.connect(self._area_finish_and_report)
                if len(self.temp_points) >= 2:
                    act_undo_pt = menu.addAction("↶ Undo Last Corner")
                    act_undo_pt.triggered.connect(self._undo_last_draw_point)
                menu.addSeparator()

            elif self.draw_mode == "PLINE" and len(self.temp_points) >= 1:
                act_enter = menu.addAction("✔ Enter / Finish & Save (ESC)")
                act_enter.triggered.connect(self._draw_finish_and_save)

                if len(self.temp_points) >= 2:
                    act_undo_pt = menu.addAction("↶ Undo Last Point (U)")
                    act_undo_pt.triggered.connect(self._undo_last_draw_point)

                menu.addSeparator()

            elif self.ucs_awaiting_first_point or self.ucs_awaiting_second_point:
                act_ucs_w = menu.addAction("🌐 World UCS (Reset 0°)")
                act_ucs_w.triggered.connect(self.cmd_ucs_world)
                if len(self.temp_points) == 1:
                    act_ucs_acc = menu.addAction("✔ Accept Origin (0° Angle)")
                    act_ucs_acc.triggered.connect(self._ucs_finish_early)
                menu.addSeparator()

            else:
                act_done = menu.addAction("✔ Enter / Complete")
                act_done.triggered.connect(lambda: self.current_tool.on_esc_finish_cb() if self.current_tool.on_esc_finish_cb else self.reset_interactive_state())
                menu.addSeparator()

            act_ortho = menu.addAction(f"⊞ Ortho Mode (F8): {'ON' if self.ortho_mode else 'OFF'}")
            act_ortho.triggered.connect(self.cmd_ortho)

            osnap_on = QgsProject.instance().snappingConfig().enabled()
            act_osnap = menu.addAction(f"🧲 OSNAP (F3): {'ON' if osnap_on else 'OFF'}")
            act_osnap.triggered.connect(self.cmd_osnap)

            menu.addSeparator()
            act_cancel = menu.addAction("✖ Cancel Without Saving")
            act_cancel.triggered.connect(self._cancel_active_command)

        else:
            cmd_map = self.cmd_dock.cmd_map if is_qt_alive(self.cmd_dock) else {}

            last_cmd = self.last_command or "L"
            act_repeat = menu.addAction(f"↻ Repeat {last_cmd}")
            if last_cmd in cmd_map:
                act_repeat.triggered.connect(lambda _, c=last_cmd: self.safe_run(cmd_map[c], cmd_code=c))

            recent_menu = menu.addMenu("🕒 Recent Commands")
            for rc in self.recent_commands:
                if rc in cmd_map:
                    a = recent_menu.addAction(rc)
                    a.triggered.connect(lambda _, c=rc: self.safe_run(cmd_map[c], cmd_code=c))

            menu.addSeparator()

            draw_menu = menu.addMenu("✏ Draw & Measure")
            for lbl, fn, code in [
                ("╱ Line - Continuous Exploded Parts (L)", self.cmd_line, "L"),
                ("⌇ Polyline - Single Connected (PL)", self.cmd_pline, "PL"),
                ("◯ Circle (C)", self.cmd_circle, "C"),
                ("⬡ Area (AA)", self.cmd_area, "AA"),
                ("• Point Quadrant (PO)", self.cmd_point, "PO"),
            ]:
                a = draw_menu.addAction(lbl)
                a.triggered.connect(lambda _, f=fn, c=code: self.safe_run(f, cmd_code=c))

            mod_menu = menu.addMenu("🛠 Modify")
            for lbl, fn, code in [
                ("↖ Select Objects", self.cmd_select, None),
                ("⧉ Copy (CO)", self.cmd_copy, "CO"),
                ("⤢ Stretch / Vertex (S)", self.cmd_stretch, "S"),
                ("💥 Explode (X)", self.cmd_explode, "X"),
                ("🗑 Erase (E)", self.cmd_erase, "E"),
            ]:
                a = mod_menu.addAction(lbl)
                a.triggered.connect(lambda _, f=fn, c=code: self.safe_run(f, cmd_code=c))

            layer = self.iface.activeLayer()
            sel_count = layer.selectedFeatureCount() if isinstance(layer, QgsVectorLayer) else 0
            if sel_count > 0:
                menu.addSeparator()
                act_col = menu.addAction(f"🎨 Change Selected Color ({sel_count} obj)")
                act_col.triggered.connect(lambda: self.safe_run(self.cmd_color, cmd_code="COL"))

                lt_menu = menu.addMenu(f"〰 Selected ISO Linetype ({sel_count} obj)")
                for lt_name in ISO_LINETYPES.keys():
                    a = lt_menu.addAction(lt_name)
                    a.triggered.connect(lambda _, n=lt_name: self.set_active_linetype(n))

                act_desel = menu.addAction("⬜ Deselect All")
                act_desel.triggered.connect(lambda: layer.removeSelection())

            menu.addSeparator()

            unit_menu = menu.addMenu(f"📏 Survey Units [{self.active_unit}]")
            for u_name in SURVEY_UNITS.keys():
                a = unit_menu.addAction(u_name)
                a.triggered.connect(lambda _, u=u_name: self.set_survey_unit(u))

            ucs_menu = menu.addMenu("📐 UCS / Coordinates")
            a_ucs = ucs_menu.addAction("📐 Align UCS to Line (UCS)")
            a_ucs.triggered.connect(lambda: self.safe_run(self.cmd_ucs, cmd_code="UCS"))
            a_ucsw = ucs_menu.addAction("🌐 Reset UCS to World (UCSW)")
            a_ucsw.triggered.connect(self.cmd_ucs_world)

            menu.addSeparator()

            act_pan = menu.addAction("✋ Pan (P)")
            act_pan.triggered.connect(self.cmd_pan)
            act_zw = menu.addAction("🔎 Zoom Window (Z)")
            act_zw.triggered.connect(self.cmd_zoom_window)
            act_ze = menu.addAction("🔍 Zoom Extents (ZE)")
            act_ze.triggered.connect(self.cmd_zoom_extents)

        menu.exec_(global_pos)

    def _cancel_active_command(self):
        self.reset_interactive_state()
        self.log("*Cancel*")

    def _undo_last_draw_point(self):
        if len(self.temp_points) > 1:
            self.temp_points.pop()
            if self.draw_mode == "AREA":
                self._update_area_rubberband()
            else:
                self._update_draw_rubberband()
            self.log(f"Undo last point ({len(self.temp_points)} point(s) remaining).")

    def get_unit_info(self):
        return SURVEY_UNITS.get(self.active_unit, SURVEY_UNITS["Metres (m)"])

    def to_utm_metres(self, user_value):
        """
        Converts user input value in active_unit to UTM metres:
        - Gunter Links (lk): user_value * 1.00584 -> Metric Links, then * 0.20 m
        - Metric Links (mlk): user_value unchanged -> * 0.20 m
        - Other units: user_value * factor_to_m
        """
        val = float(user_value)
        if self.active_unit == "Gunter Links (lk)":
            mlk_val = gunter_to_metric_links(val)
            return mlk_val * METRIC_LINK_TO_METRES
        if self.active_unit == "Metric Links (mlk)":
            return val * METRIC_LINK_TO_METRES
        return val * self.get_unit_info()["factor_to_m"]

    def from_utm_metres(self, metres_value):
        factor = self.get_unit_info()["factor_to_m"]
        return float(metres_value) / factor if factor > 0 else float(metres_value)

    def format_metres_note(self, metres_value):
        if self.active_unit == "Metres (m)":
            return ""
        return f"= {metres_value:.4f} m"

    def set_survey_unit(self, unit_name):
        if unit_name not in SURVEY_UNITS:
            return
        self.active_unit = unit_name
        factor = SURVEY_UNITS[unit_name]["factor_to_m"]
        if is_qt_alive(self.cmd_dock) and hasattr(self.cmd_dock, "unit_combo"):
            idx = self.cmd_dock.unit_combo.findText(unit_name)
            if idx >= 0:
                self.cmd_dock.unit_combo.blockSignals(True)
                self.cmd_dock.unit_combo.setCurrentIndex(idx)
                self.cmd_dock.unit_combo.blockSignals(False)
        self.log(f"UNIT switched to '{unit_name}' (1 {SURVEY_UNITS[unit_name]['short']} = {factor:.6f} m).")
        if self.acad_mode_active:
            self.canvas.setFocus()

    def cmd_gunter_links(self):
        self.set_survey_unit("Gunter Links (lk)")

    def cmd_metric_links(self):
        self.set_survey_unit("Metric Links (mlk)")

    def cmd_feet_unit(self):
        self.set_survey_unit("Feet (ft)")

    def cmd_metres_unit(self):
        self.set_survey_unit("Metres (m)")

    def cmd_units(self):
        names = list(SURVEY_UNITS.keys())
        cur_idx = names.index(self.active_unit) if self.active_unit in names else 0
        chosen, ok = QInputDialog.getItem(
            self.iface.mainWindow(),
            "Survey Drawing Units",
            "Select Input Unit (auto-converts to UTM Metres):",
            names, cur_idx, False
        )
        if ok and chosen:
            self.set_survey_unit(chosen)

    def initGui(self):
        sys.excepthook = self._silent_excepthook

        self.act_ws = QAction("⬛ AutoCAD Workspace", self.iface.mainWindow())
        self.act_ws.setCheckable(True)
        self.act_ws.setChecked(False)
        self.act_ws.triggered.connect(self.toggle_autocad_workspace)
        self.tb_master.addAction(self.act_ws)

        self.act_la = QAction("📑 Layers (LA)", self.iface.mainWindow())
        self.act_la.triggered.connect(lambda: self.safe_run(self.toggle_layer_manager, cmd_code="LA"))
        self.tb_master.addAction(self.act_la)

        self.act_cmd = QAction("⌨ Command Bar", self.iface.mainWindow())
        self.act_cmd.triggered.connect(lambda: self.safe_run(self.toggle_command_bar))
        self.tb_master.addAction(self.act_cmd)

        sb = self.iface.mainWindow().statusBar()
        if sb:
            self.status_credit_lbl = QLabel(f"  {CREDIT_TEXT}  ")
            self.status_credit_lbl.setStyleSheet(
                "color: #00ffff; background-color: #132232; border: 1px solid #00a8ff; "
                "padding: 3px 12px; font-weight: bold; font-size: 13px; border-radius: 4px;"
            )
            sb.addPermanentWidget(self.status_credit_lbl)

        QApplication.instance().installEventFilter(self.global_filter)
        QTimer.singleShot(600, self.startup_keep_off)

    def startup_keep_off(self):
        """Keeps AutoCAD Workspace and Layer Properties Panel OFF at startup."""
        try:
            self.act_ws.setChecked(False)
            self.acad_mode_active = False
            self.apply_screenshot_toolbar_state(enforce_strict=True)
            if is_qt_alive(self.command_bar_dock):
                self.command_bar_dock.setVisible(False)
            if is_qt_alive(self.cmd_dock):
                self.cmd_dock.setVisible(False)
            if is_qt_alive(self.layer_dock):
                self.layer_dock.setVisible(False)
        except Exception:
            pass

    def _safe_remove_canvas_item(self, item):
        try:
            if is_qt_alive(item) and is_qt_alive(self.canvas) and self.canvas.scene():
                self.canvas.scene().removeItem(item)
        except Exception:
            pass

    def enable_full_osnap(self):
        try:
            cfg = QgsProject.instance().snappingConfig()
            cfg.setEnabled(True)
            cfg.setMode(QgsSnappingConfig.AllLayers)
            if hasattr(QgsSnappingConfig, "MiddleOfSegmentFlag"):
                cfg.setTypeFlag(
                    QgsSnappingConfig.VertexFlag |
                    QgsSnappingConfig.MiddleOfSegmentFlag |
                    QgsSnappingConfig.SegmentFlag
                )
            else:
                cfg.setType(QgsSnappingConfig.VertexAndSegment)
            cfg.setTolerance(15)
            cfg.setUnits(QgsTolerance.Pixels)
            QgsProject.instance().setSnappingConfig(cfg)
            self._update_osnap_button(True)
        except Exception:
            pass

    def _update_osnap_button(self, is_on):
        if is_qt_alive(self.cmd_dock) and hasattr(self.cmd_dock, "osnap_btn"):
            self.cmd_dock.osnap_btn.setText(f"OSNAP (F3): {'ON' if is_on else 'OFF'}")
            if is_on:
                self.cmd_dock.osnap_btn.setStyleSheet("background-color: #2b6cb0; color: #ffffff; border: 1px solid #63b3ed; padding: 2px 6px; font-size: 10px; font-weight: bold;")
            else:
                self.cmd_dock.osnap_btn.setStyleSheet("background-color: #2d2d30; color: #cccccc; border: 1px solid #454545; padding: 2px 6px; font-size: 10px;")

    def toggle_autocad_workspace(self, checked):
        try:
            if checked:
                self.enable_autocad_workspace()
            else:
                self.restore_qgis_workspace()
        except Exception:
            pass

    def enable_autocad_workspace(self):
        """Turns ON AutoCAD Workspace without auto-enabling Layer Properties Panel."""
        self.apply_screenshot_toolbar_state(enforce_strict=False)
        self.enable_full_osnap()
        self.canvas.setCanvasColor(QColor("#212830"))
        self.canvas.setSelectionColor(QColor("#00a8ff"))
        self.canvas.setCursor(Qt.CrossCursor)
        self.canvas.refresh()

        if not is_qt_alive(self.command_bar_dock):
            self.command_bar_dock = CADCommandBarDock(self)
            self.iface.addDockWidget(Qt.TopDockWidgetArea, self.command_bar_dock)
        self.command_bar_dock.setVisible(True)

        if not is_qt_alive(self.cmd_dock):
            self.cmd_dock = CADCommandDock(self)
            self.iface.addDockWidget(Qt.BottomDockWidgetArea, self.cmd_dock)
        self.cmd_dock.setVisible(True)

        if is_qt_alive(self.layer_dock):
            self.layer_dock.setVisible(False)

        self.acad_mode_active = True
        if is_qt_alive(self.act_ws):
            self.act_ws.blockSignals(True)
            self.act_ws.setChecked(True)
            self.act_ws.blockSignals(False)
        self.canvas.setFocus()
        self.log("AutoCAD Workspace ON — Top Command Bar & Bottom Command Line active.")

    def restore_qgis_workspace(self):
        self.acad_mode_active = False
        self.clear_ucs_triad()
        self.apply_screenshot_toolbar_state(enforce_strict=False)

        if is_qt_alive(self.command_bar_dock):
            self.command_bar_dock.setVisible(False)
        if is_qt_alive(self.cmd_dock):
            self.cmd_dock.setVisible(False)
        if is_qt_alive(self.layer_dock):
            self.layer_dock.setVisible(False)

        if is_qt_alive(self.canvas):
            self.canvas.setCanvasColor(QColor("#ffffff"))
            self.canvas.setRotation(0.0)
            self.canvas.setCursor(Qt.ArrowCursor)
            self.canvas.refresh()
        if is_qt_alive(self.act_ws):
            self.act_ws.blockSignals(True)
            self.act_ws.setChecked(False)
            self.act_ws.blockSignals(False)

    def reset_interactive_state(self):
        self.temp_points = []
        self.active_circle_preview = None
        self.ucs_awaiting_first_point = False
        self.ucs_awaiting_second_point = False
        if is_qt_alive(self.hud):
            self.hud.hide_hud()
        if is_qt_alive(self.area_center_lbl):
            self.area_center_lbl.hide()
        self._safe_remove_canvas_item(self.rubber_band)
        self._safe_remove_canvas_item(self.secondary_band)
        self.rubber_band = None
        self.secondary_band = None
        if is_qt_alive(self.current_tool):
            try:
                self.canvas.unsetMapTool(self.current_tool)
            except Exception:
                pass
        self.current_tool = None
        if self.acad_mode_active and is_qt_alive(self.canvas):
            self.canvas.setCursor(Qt.CrossCursor)
            self.canvas.setFocus()

    def _record_recent_command(self, cmd_code):
        if not cmd_code:
            return
        self.last_command = cmd_code
        if cmd_code in self.recent_commands:
            self.recent_commands.remove(cmd_code)
        self.recent_commands.insert(0, cmd_code)
        self.recent_commands = self.recent_commands[:6]

    def safe_run(self, func, cmd_code=None):
        try:
            if cmd_code:
                self._record_recent_command(cmd_code)
            self.reset_interactive_state()
            func()
        except Exception as e:
            self.log(f"Command notice: {str(e)}")

    def unload(self):
        sys.excepthook = self._orig_excepthook
        try:
            QApplication.instance().removeEventFilter(self.global_filter)
        except Exception:
            pass
        self.reset_interactive_state()
        self.clear_ucs_triad()
        self.restore_qgis_workspace()
        try:
            if is_qt_alive(self.status_credit_lbl):
                sb = self.iface.mainWindow().statusBar()
                if sb:
                    sb.removeWidget(self.status_credit_lbl)
                self.status_credit_lbl.deleteLater()
        except Exception:
            pass
        try:
            if is_qt_alive(self.tb_master):
                self.iface.mainWindow().removeToolBar(self.tb_master)
        except Exception:
            pass
        for dock in [self.command_bar_dock, self.layer_dock, self.cmd_dock]:
            try:
                if is_qt_alive(dock):
                    self.iface.removeDockWidget(dock)
            except Exception:
                pass

    def log(self, msg):
        if is_qt_alive(self.cmd_dock):
            self.cmd_dock.append_log(msg)

    def set_active_linetype(self, ltype_name):
        self.active_linetype = ltype_name
        layer = self.iface.activeLayer()

        if isinstance(layer, QgsVectorLayer):
            changed_count = apply_style_to_selected_or_layer(layer, ltype_name=ltype_name, iface=self.iface)
            if changed_count > 0:
                self.log(f"LINETYPE '{ltype_name}' applied ONLY to {changed_count} selected object(s).")
            else:
                self.log(f"Default LINETYPE set to '{ltype_name}'.")

        if is_qt_alive(self.command_bar_dock) and hasattr(self.command_bar_dock, "ltype_combo"):
            idx = self.command_bar_dock.ltype_combo.findText(ltype_name)
            if idx >= 0:
                self.command_bar_dock.ltype_combo.blockSignals(True)
                self.command_bar_dock.ltype_combo.setCurrentIndex(idx)
                self.command_bar_dock.ltype_combo.blockSignals(False)

        if self.acad_mode_active:
            self.canvas.setFocus()

    def cmd_ltype(self):
        self._record_recent_command("LT")
        names = list(ISO_LINETYPES.keys())
        cur_idx = names.index(self.active_linetype) if self.active_linetype in names else 0
        chosen, ok = QInputDialog.getItem(
            self.iface.mainWindow(),
            "AutoCAD Linetype",
            "Select ISO Linetype (applies to selected objects only):",
            names, cur_idx, False
        )
        if ok and chosen:
            self.set_active_linetype(chosen)

    def cmd_color(self):
        self._record_recent_command("COL")
        layer = self.iface.activeLayer()
        if not isinstance(layer, QgsVectorLayer):
            self.log("COLOR (COL): Select a layer or object first.")
            return

        c = QColorDialog.getColor(QColor(self.active_color_hex), self.iface.mainWindow(), "Select Color for Selected Object(s)")
        if not c.isValid():
            return

        hex_col = c.name()
        self.active_color_hex = hex_col
        changed_count = apply_style_to_selected_or_layer(layer, color_hex=hex_col, iface=self.iface)

        if is_qt_alive(self.command_bar_dock) and hasattr(self.command_bar_dock, "color_btn"):
            self.command_bar_dock.color_btn.setStyleSheet(f"background-color: {hex_col}; color: #000000; font-weight: bold; font-size: 11px; padding: 2px 7px; border: 1px solid #ffffff;")

        if changed_count > 0:
            self.log(f"COLOR '{hex_col}' applied ONLY to {changed_count} selected object(s) in '{layer.name()}'.")
        else:
            self.log(f"Default COLOR set to '{hex_col}'.")

    def world_to_ucs(self, pt):
        if not self.ucs_active:
            return pt.x(), pt.y()
        dx = pt.x() - self.ucs_origin.x()
        dy = pt.y() - self.ucs_origin.y()
        rad = math.radians(-self.ucs_angle_deg)
        ux = dx * math.cos(rad) - dy * math.sin(rad)
        uy = dx * math.sin(rad) + dy * math.cos(rad)
        return ux, uy

    def ucs_to_world(self, ux, uy):
        if not self.ucs_active:
            return QgsPointXY(ux, uy)
        rad = math.radians(self.ucs_angle_deg)
        wx = self.ucs_origin.x() + ux * math.cos(rad) - uy * math.sin(rad)
        wy = self.ucs_origin.y() + ux * math.sin(rad) + uy * math.cos(rad)
        return QgsPointXY(wx, wy)

    def draw_ucs_triad(self, custom_origin=None):
        self.clear_ucs_triad()
        origin = custom_origin if custom_origin is not None else (self.ucs_origin if self.ucs_active else None)
        if origin is None:
            return

        extent = self.canvas.extent()
        axis_len = max(extent.width(), extent.height()) * 0.14
        if axis_len <= 0:
            axis_len = 30.0

        rad_x = math.radians(self.ucs_angle_deg)
        rad_y = math.radians(self.ucs_angle_deg + 90.0)

        p_xpos = QgsPointXY(origin.x() + axis_len * math.cos(rad_x), origin.y() + axis_len * math.sin(rad_x))
        p_xneg = QgsPointXY(origin.x() - axis_len * 0.75 * math.cos(rad_x), origin.y() - axis_len * 0.75 * math.sin(rad_x))
        p_ypos = QgsPointXY(origin.x() + axis_len * math.cos(rad_y), origin.y() + axis_len * math.sin(rad_y))
        p_yneg = QgsPointXY(origin.x() - axis_len * 0.75 * math.cos(rad_y), origin.y() - axis_len * 0.75 * math.sin(rad_y))

        self.ucs_x_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.ucs_x_band.setColor(QColor("#ff3b30"))
        self.ucs_x_band.setWidth(2)
        self.ucs_x_band.setToGeometry(QgsGeometry.fromPolylineXY([p_xneg, origin, p_xpos]), None)

        self.ucs_y_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.ucs_y_band.setColor(QColor("#34c759"))
        self.ucs_y_band.setWidth(2)
        self.ucs_y_band.setToGeometry(QgsGeometry.fromPolylineXY([p_yneg, origin, p_ypos]), None)

    def clear_ucs_triad(self):
        self._safe_remove_canvas_item(self.ucs_x_band)
        self._safe_remove_canvas_item(self.ucs_y_band)
        self.ucs_x_band = None
        self.ucs_y_band = None

    def cmd_ucs(self):
        self._record_recent_command("UCS")
        self.temp_points = []
        self.ucs_awaiting_first_point = True
        self.ucs_awaiting_second_point = False

        self.secondary_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.secondary_band.setColor(QColor("#ff3b30"))
        self.secondary_band.setWidth(2)

        self.hud.configure_fields("Origin X:", show_second=True, label2="Y:", auto_focus=False)

        self.current_tool = InteractiveCADMapTool(
            self,
            on_click_cb=self._ucs_click,
            on_move_cb=self._ucs_move,
            on_cells_cb=self._ucs_cells_entered,
            on_esc_finish_cb=self._ucs_cancel,
            use_ucs_ortho=False
        )
        self.canvas.setMapTool(self.current_tool)
        self.canvas.setFocus()
        self.log("UCS: Click Origin point on map (or press Enter/Space again for World):")

    def _ucs_cancel(self):
        self.reset_interactive_state()
        self.log("UCS cancelled.")

    def _ucs_move(self, pt):
        if len(self.temp_points) == 0:
            self.hud.update_live(f"{pt.x():.2f}", f"{pt.y():.2f}", auto_focus=False)
        elif len(self.temp_points) == 1 and is_qt_alive(self.secondary_band):
            orig = self.temp_points[0]
            ang = math.degrees(math.atan2(pt.y() - orig.y(), pt.x() - orig.x())) % 360.0
            self.hud.update_live(f"{ang:.2f}", "", auto_focus=True)
            self.secondary_band.setToGeometry(QgsGeometry.fromPolylineXY([orig, pt]), None)

    def _ucs_click(self, pt, btn):
        if len(self.temp_points) == 0:
            self.ucs_awaiting_first_point = False
            self.ucs_awaiting_second_point = True
            self.temp_points.append(pt)
            self.hud.configure_fields("X-Axis Ang°:", show_second=False, auto_focus=True)
            self.log("UCS: Click 2nd point along the line to set X-Axis direction (or type Angle + Enter):")
        elif len(self.temp_points) == 1:
            orig = self.temp_points[0]
            if math.hypot(pt.x() - orig.x(), pt.y() - orig.y()) == 0:
                self._apply_ucs(orig, 0.0)
            else:
                ang = math.degrees(math.atan2(pt.y() - orig.y(), pt.x() - orig.x()))
                self._apply_ucs(orig, ang)

    def _ucs_cells_entered(self, v1_str, v2_str, v3_str, cursor_pt):
        if len(self.temp_points) == 0:
            if not v1_str:
                self.cmd_ucs_world()
                return
            try:
                self._ucs_click(QgsPointXY(eval_math_expr(v1_str), eval_math_expr(v2_str)), Qt.LeftButton)
            except ValueError:
                pass
        elif len(self.temp_points) == 1:
            if not v1_str:
                self._apply_ucs(self.temp_points[0], 0.0)
            else:
                try:
                    ang = eval_math_expr(v1_str)
                    self._apply_ucs(self.temp_points[0], ang)
                except ValueError:
                    self.log("Enter valid X-axis angle or expression.")

    def _ucs_finish_early(self):
        if len(self.temp_points) == 0:
            self.cmd_ucs_world()
        elif len(self.temp_points) == 1:
            self._apply_ucs(self.temp_points[0], 0.0)

    def _apply_ucs(self, origin_pt, angle_deg):
        self.reset_interactive_state()
        self.ucs_active = True
        self.ucs_origin = origin_pt
        self.ucs_angle_deg = angle_deg % 360.0

        self.canvas.setRotation(-self.ucs_angle_deg)
        self.canvas.refresh()
        self.draw_ucs_triad()

        if is_qt_alive(self.cmd_dock):
            self.cmd_dock.ucs_btn.setText(f"UCS: {self.ucs_angle_deg:.1f}°")
            self.cmd_dock.ucs_btn.setStyleSheet("background-color: #007acc; color: #ffffff; border: 1px solid #00ffff; padding: 2px 6px; font-size: 10px; font-weight: bold;")
        self.log(f"UCS Aligned -> Origin=({origin_pt.x():.2f}, {origin_pt.y():.2f}), X-Axis={self.ucs_angle_deg:.2f}°.")

    def cmd_ucs_world(self):
        self.reset_interactive_state()
        self.ucs_active = False
        self.ucs_origin = QgsPointXY(0.0, 0.0)
        self.ucs_angle_deg = 0.0
        self.clear_ucs_triad()
        self.canvas.setRotation(0.0)
        self.canvas.refresh()

        if is_qt_alive(self.cmd_dock):
            self.cmd_dock.ucs_btn.setText("UCS: WORLD")
            self.cmd_dock.ucs_btn.setStyleSheet("background-color: #2d2d30; color: #cccccc; border: 1px solid #454545; padding: 2px 6px; font-size: 10px;")
        self.log("UCS Reset to *WORLD* (Origin = 0,0 | Rotation = 0°).")

    def get_or_create_layer(self, required_geom_type=None):
        geom_map = {
            "LineString": QgsWkbTypes.LineGeometry,
            "Point": QgsWkbTypes.PointGeometry,
        }
        layer = self.iface.activeLayer()

        if isinstance(layer, QgsVectorLayer):
            if layer.readOnly():
                self.log(f"Layer '{layer.name()}' is LOCKED. Unlock in Layer Manager (LA).")
                return None
            if required_geom_type is None or layer.geometryType() == geom_map[required_geom_type]:
                if not layer.isEditable():
                    layer.startEditing()
                return layer

        if required_geom_type:
            target_qtype = geom_map[required_geom_type]
            for lyr in QgsProject.instance().mapLayers().values():
                if isinstance(lyr, QgsVectorLayer) and not lyr.readOnly() and lyr.geometryType() == target_qtype:
                    self.iface.setActiveLayer(lyr)
                    if not lyr.isEditable():
                        lyr.startEditing()
                    if is_qt_alive(self.layer_dock):
                        self.layer_dock.refresh_layers()
                    return lyr

        gtype = required_geom_type or "LineString"
        layer_name = f"0_CAD_{gtype}s"
        crs = QgsProject.instance().crs().authid() or "EPSG:3857"
        new_layer = QgsVectorLayer(f"{gtype}?crs={crs}", layer_name, "memory")
        new_layer.setCustomProperty("acad_base_color", self.active_color_hex)
        rebuild_schema_free_renderer(new_layer, self.iface)
        QgsProject.instance().addMapLayer(new_layer)
        self.iface.setActiveLayer(new_layer)
        new_layer.startEditing()
        self.log(f"Created layer '{layer_name}'.")
        if is_qt_alive(self.layer_dock):
            self.layer_dock.refresh_layers()
        return new_layer

    def add_geom_to_layer(self, layer, geom, refresh_now=True):
        if not isinstance(layer, QgsVectorLayer):
            return
        g = QgsGeometry(geom)
        feat = QgsFeature(layer.fields())
        feat.setGeometry(g)
        layer.addFeature(feat)

        new_fid = feat.id()
        if new_fid is not None:
            style_map = _get_layer_style_map(layer)
            style_map[str(new_fid)] = {
                "ltype": self.active_linetype,
                "color": self.active_color_hex,
            }
            _save_layer_style_map(layer, style_map)

        if refresh_now:
            rebuild_schema_free_renderer(layer, self.iface)
            layer.triggerRepaint()
            self.canvas.refresh()

    def make_circle_points(self, center_pt, radius, segments=CIRCLE_SEGMENTS):
        return [
            QgsPointXY(
                center_pt.x() + radius * math.cos(2.0 * math.pi * i / segments),
                center_pt.y() + radius * math.sin(2.0 * math.pi * i / segments)
            )
            for i in range(segments + 1)
        ]

    # =========================================================================
    # AUTOCAD AREA (AA) COMMAND WITH SIMULTANEOUS CENTER AREA DISPLAY
    # =========================================================================
    def cmd_area(self):
        self._record_recent_command("AA")
        self.draw_mode = "AREA"
        self.temp_points = []

        self.rubber_band = QgsRubberBand(self.canvas, QgsWkbTypes.PolygonGeometry)
        self.rubber_band.setColor(QColor(0, 255, 255, 65))
        self.rubber_band.setWidth(2)

        self.secondary_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.secondary_band.setColor(QColor("#00ffff"))
        self.secondary_band.setWidth(2)

        self.hud.configure_fields("Area(m²):", show_second=True, label2="Perim(m):", auto_focus=False)

        self.current_tool = InteractiveCADMapTool(
            self,
            on_click_cb=self._area_click,
            on_move_cb=self._area_move,
            on_cells_cb=self._area_cells_entered,
            on_esc_finish_cb=self._area_finish_and_report,
            use_ucs_ortho=True
        )
        self.canvas.setMapTool(self.current_tool)
        self.canvas.setFocus()
        self.log("AREA (AA): Click boundary corners on map (live area shows in center from 3+ points) -> press Enter to finish:")

    def _compute_polygon_metrics(self, pts):
        if len(pts) < 3:
            return 0.0, 0.0, None
        ring = pts + [pts[0]] if pts[0] != pts[-1] else list(pts)
        geom = QgsGeometry.fromPolygonXY([ring])
        c_geom = geom.centroid()
        center_pt = c_geom.asPoint() if c_geom and not c_geom.isEmpty() else QgsPointXY(
            sum(p.x() for p in pts) / len(pts),
            sum(p.y() for p in pts) / len(pts)
        )
        return abs(geom.area()), geom.length(), center_pt

    def _update_area_rubberband(self, preview_pt=None):
        if not is_qt_alive(self.rubber_band) or len(self.temp_points) == 0:
            return
        pts = list(self.temp_points)
        if preview_pt is not None:
            pts.append(preview_pt)
        if len(pts) >= 3:
            self.rubber_band.setToGeometry(QgsGeometry.fromPolygonXY([pts + [pts[0]]]), None)
            area_m2, perim_m, center_pt = self._compute_polygon_metrics(pts)
            sqft = area_m2 * 10.7639104167
            acres = area_m2 / 4046.8564224
            cents = acres * 100.0
            if center_pt is not None and is_qt_alive(self.area_center_lbl):
                txt = (
                    f"Area: {area_m2:.2f} m² ({cents:.2f} Cents)\n"
                    f"{sqft:.1f} sq.ft | {acres:.4f} Ac | Perim: {perim_m:.2f} m"
                )
                self.area_center_lbl.update_center_text(self.canvas, center_pt, txt)
        else:
            self.rubber_band.reset(QgsWkbTypes.PolygonGeometry)
            if is_qt_alive(self.area_center_lbl):
                self.area_center_lbl.hide()

    def _area_move(self, pt):
        if len(self.temp_points) == 0:
            ux, uy = self.world_to_ucs(pt)
            self.hud.update_live(f"{ux:.2f}", f"{uy:.2f}", auto_focus=False)
            return

        p_last = self.temp_points[-1]
        if is_qt_alive(self.secondary_band):
            self.secondary_band.setToGeometry(QgsGeometry.fromPolylineXY([p_last, pt]), None)

        preview_pts = list(self.temp_points) + [pt]
        self._update_area_rubberband(preview_pt=pt)
        area_m2, perim_m, _ = self._compute_polygon_metrics(preview_pts)
        self.hud.update_live(f"{area_m2:.2f}", f"{perim_m:.2f}", auto_focus=False)

    def _area_click(self, pt, btn):
        self.temp_points.append(pt)
        self._update_area_rubberband()
        area_m2, perim_m, _ = self._compute_polygon_metrics(self.temp_points)
        if len(self.temp_points) >= 3:
            cents = (area_m2 / 4046.8564224) * 100.0
            self.log(f"AREA (AA) [{len(self.temp_points)} pts]: Area = {area_m2:.3f} m² ({cents:.2f} Cents) | Perim = {perim_m:.3f} m. Click more points or press Enter.")
        else:
            self.log(f"AREA (AA): Corner {len(self.temp_points)} placed. Click next corner...")

    def _area_cells_entered(self, v1_str, v2_str, v3_str, cursor_pt):
        if len(self.temp_points) >= 3:
            self._area_finish_and_report()
        elif cursor_pt is not None:
            self._area_click(cursor_pt, Qt.LeftButton)

    def _area_finish_and_report(self):
        pts = list(self.temp_points)
        self.reset_interactive_state()
        if len(pts) < 3:
            self.log("AREA (AA): At least 3 points required to calculate area.")
            return
        area_m2, perim_m, _ = self._compute_polygon_metrics(pts)
        sqft = area_m2 * 10.7639104167
        acres = area_m2 / 4046.8564224
        cents = acres * 100.0
        self.log(
            f"AREA RESULT -> {area_m2:.4f} m²  |  {sqft:.2f} sq.ft  |  {acres:.4f} Acres  |  {cents:.2f} Cents  |  Perimeter = {perim_m:.3f} m"
        )

    def cmd_point(self):
        self._record_recent_command("PO")
        layer = self.get_or_create_layer("Point")
        if not layer:
            return
        self.target_cad_layer = layer

        if self.ucs_active:
            self.po_origin = self.ucs_origin
        else:
            self.po_origin = self.canvas.extent().center()
            self.draw_ucs_triad(custom_origin=self.po_origin)

        self.secondary_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.secondary_band.setColor(QColor("#00ffff"))
        self.secondary_band.setWidth(2)

        u_short = self.get_unit_info()["short"]
        self.hud.configure_fields("Quad(1-4):", show_second=True, label2=f"X({u_short}):", show_third=True, label3=f"Y({u_short}):")

        self.current_tool = InteractiveCADMapTool(
            self,
            on_click_cb=self._point_click,
            on_move_cb=self._point_move,
            on_cells_cb=self._point_cells_entered,
            on_esc_finish_cb=self._point_finish,
            use_ucs_ortho=False
        )
        self.canvas.setMapTool(self.current_tool)
        self.log(f"POINT (PO) [{self.active_unit}] from Origin ({self.po_origin.x():.2f}, {self.po_origin.y():.2f}) -> Enter Quad (1-4), X, Y + Enter:")

    def _point_finish(self):
        self.reset_interactive_state()
        if not self.ucs_active:
            self.clear_ucs_triad()
        self.log("POINT (PO) finished.")

    def _compute_quadrant_world_point(self, quad_num, dx_metres, dy_metres):
        signs = {
            1: (1.0, 1.0),
            2: (-1.0, 1.0),
            3: (-1.0, -1.0),
            4: (1.0, -1.0),
        }
        sx, sy = signs.get(quad_num, (1.0, 1.0))
        ux_m = sx * abs(dx_metres)
        uy_m = sy * abs(dy_metres)

        rad = math.radians(self.ucs_angle_deg)
        wx = self.po_origin.x() + ux_m * math.cos(rad) - uy_m * math.sin(rad)
        wy = self.po_origin.y() + ux_m * math.sin(rad) + uy_m * math.cos(rad)
        return QgsPointXY(wx, wy), ux_m, uy_m

    def _point_move(self, pt):
        dx_m = pt.x() - self.po_origin.x()
        dy_m = pt.y() - self.po_origin.y()
        rad = math.radians(-self.ucs_angle_deg)
        ux_m = dx_m * math.cos(rad) - dy_m * math.sin(rad)
        uy_m = dx_m * math.sin(rad) + dy_m * math.cos(rad)

        if ux_m >= 0 and uy_m >= 0:
            q = 1
        elif ux_m < 0 and uy_m >= 0:
            q = 2
        elif ux_m < 0 and uy_m < 0:
            q = 3
        else:
            q = 4

        ux_disp = self.from_utm_metres(abs(ux_m))
        uy_disp = self.from_utm_metres(abs(uy_m))
        m_note = f"= ({abs(ux_m):.2f}m, {abs(uy_m):.2f}m)" if self.active_unit != "Metres (m)" else ""

        if is_qt_alive(self.secondary_band):
            self.secondary_band.setToGeometry(QgsGeometry.fromPolylineXY([self.po_origin, pt]), None)
        self.hud.update_live(str(q), f"{ux_disp:.2f}", f"{uy_disp:.2f}", auto_focus=True, metres_note=m_note)

    def _point_click(self, pt, btn):
        self.add_geom_to_layer(self.target_cad_layer, QgsGeometry.fromPointXY(pt))
        self.log(f"Point placed at UTM ({pt.x():.3f} m, {pt.y():.3f} m). Enter next Quadrant (1-4) or ESC.")

    def _point_cells_entered(self, v1_str, v2_str, v3_str, cursor_pt):
        try:
            q = int(round(eval_math_expr(v1_str)))
            if q not in (1, 2, 3, 4):
                self.log("Quadrant must be 1, 2, 3, or 4 (Q1:+X,+Y | Q2:-X,+Y | Q3:-X,-Y | Q4:+X,-Y).")
                return
            x_user = eval_math_expr(v2_str) if v2_str else 0.0
            y_user = eval_math_expr(v3_str) if v3_str else 0.0

            x_m = self.to_utm_metres(x_user)
            y_m = self.to_utm_metres(y_user)

            world_pt, ux_m, uy_m = self._compute_quadrant_world_point(q, x_m, y_m)
            self.add_geom_to_layer(self.target_cad_layer, QgsGeometry.fromPointXY(world_pt))
            if is_qt_alive(self.secondary_band):
                self.secondary_band.setToGeometry(QgsGeometry.fromPolylineXY([self.po_origin, world_pt]), None)

            u_short = self.get_unit_info()["short"]
            self.hud.configure_fields("Quad(1-4):", show_second=True, label2=f"X({u_short}):", show_third=True, label3=f"Y({u_short}):")
            self.log(f"Point Q{q}: {x_user:.2f} {u_short}, {y_user:.2f} {u_short} -> Converted = ({ux_m:+.4f} m, {uy_m:+.4f} m) | UTM ({world_pt.x():.3f}, {world_pt.y():.3f}).")
        except ValueError as e:
            self.log(f"Invalid expression: {e}")

    def cmd_line(self):
        self._record_recent_command("L")
        self._start_continuous_draw(mode="LINE")

    def cmd_pline(self):
        self._record_recent_command("PL")
        self._start_continuous_draw(mode="PLINE")

    def _start_continuous_draw(self, mode="LINE"):
        layer = self.get_or_create_layer("LineString")
        if not layer:
            return
        self.target_cad_layer = layer
        self.draw_mode = mode
        self.temp_points = []

        self.rubber_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.rubber_band.setColor(QColor(self.active_color_hex))
        self.rubber_band.setWidth(2)

        self.secondary_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.secondary_band.setColor(QColor("#00ffff"))
        self.secondary_band.setWidth(2)

        self.hud.configure_fields("UCS X(m):", show_second=True, label2="Y(m):")

        self.current_tool = InteractiveCADMapTool(
            self,
            on_click_cb=self._draw_click,
            on_move_cb=self._draw_move,
            on_cells_cb=self._draw_cells_entered,
            on_esc_finish_cb=self._draw_finish_and_save,
            use_ucs_ortho=True
        )
        self.canvas.setMapTool(self.current_tool)
        ortho_state = "ORTHO ON" if self.ortho_mode else "ORTHO OFF"
        if mode == "LINE":
            self.log(f"LINE (L) [{ortho_state} | {self.active_unit}]: Click points or enter values continuously -> Right-Click to Finish (or ESC)!")
        else:
            self.log(f"{mode} [{ortho_state} | {self.active_unit}]: Click points or enter values continuously -> press ESC to finish!")

    def _update_draw_rubberband(self, preview_pt=None):
        if not is_qt_alive(self.rubber_band) or len(self.temp_points) == 0:
            return
        if len(self.temp_points) >= 2:
            self.rubber_band.setToGeometry(QgsGeometry.fromPolylineXY(self.temp_points), None)

    def _draw_move(self, pt):
        if not self.temp_points:
            ux, uy = self.world_to_ucs(pt)
            self.hud.update_live(f"{ux:.2f}", f"{uy:.2f}", auto_focus=True)
            return

        p_last = self.temp_points[-1]
        dx_m = pt.x() - p_last.x()
        dy_m = pt.y() - p_last.y()
        dist_m = math.hypot(dx_m, dy_m)
        dist_unit = self.from_utm_metres(dist_m)
        world_ang = math.degrees(math.atan2(dy_m, dx_m))
        ucs_ang = (world_ang - self.ucs_angle_deg) % 360.0

        if is_qt_alive(self.secondary_band):
            self.secondary_band.setToGeometry(QgsGeometry.fromPolylineXY([p_last, pt]), None)

        m_note = self.format_metres_note(dist_m)
        self.hud.update_live(f"{dist_unit:.3f}", f"{ucs_ang:.1f}", auto_focus=True, metres_note=m_note)

    def _draw_click(self, pt, btn):
        self.temp_points.append(pt)
        u_short = self.get_unit_info()["short"]
        self.hud.configure_fields(f"Len({u_short}):", show_second=True, label2="Ang°:")
        self._update_draw_rubberband()
        self.log(f"{self.draw_mode}: Point {len(self.temp_points)} placed. Continue clicking/typing or Right-Click to Finish.")

    def _draw_cells_entered(self, v1_str, v2_str, v3_str, cursor_pt):
        if not self.temp_points:
            try:
                world_pt = self.ucs_to_world(eval_math_expr(v1_str), eval_math_expr(v2_str))
                self._draw_click(world_pt, Qt.LeftButton)
            except ValueError as e:
                self.log(f"Invalid coordinate expression: {e}")
            return

        if not v1_str:
            return

        try:
            user_len = eval_math_expr(v1_str)
            if user_len <= 0:
                self.log("Length must be greater than 0.")
                return

            length_m = self.to_utm_metres(user_len)
            u_short = self.get_unit_info()["short"]

            p_last = self.temp_points[-1]
            if v2_str:
                ucs_ang_deg = eval_math_expr(v2_str)
                ang_rad = math.radians(ucs_ang_deg + self.ucs_angle_deg)
            elif cursor_pt is not None:
                ang_rad = math.atan2(cursor_pt.y() - p_last.y(), cursor_pt.x() - p_last.x())
            else:
                ang_rad = math.radians(self.ucs_angle_deg)

            next_pt = QgsPointXY(
                p_last.x() + length_m * math.cos(ang_rad),
                p_last.y() + length_m * math.sin(ang_rad)
            )
            self.temp_points.append(next_pt)
            self._update_draw_rubberband()
            self.hud.configure_fields(f"Len({u_short}):", show_second=True, label2="Ang°:")

            if self.active_unit == "Gunter Links (lk)":
                mlk_val = gunter_to_metric_links(user_len)
                self.log(f"{self.draw_mode} Part {len(self.temp_points)-1}: {user_len:.3f} lk -> {mlk_val:.3f} mlk = {length_m:.4f} m. Continuing...")
            elif self.active_unit == "Metric Links (mlk)":
                self.log(f"{self.draw_mode} Part {len(self.temp_points)-1}: {user_len:.3f} mlk (unchanged) = {length_m:.4f} m. Continuing...")
            else:
                self.log(f"{self.draw_mode} Part {len(self.temp_points)-1}: {user_len:.3f} {u_short} = {length_m:.4f} m. Continuing...")
        except ValueError as e:
            self.log(f"Invalid expression: {e}")

    def _draw_finish_and_save(self):
        pts = list(self.temp_points)
        layer = self.target_cad_layer
        mode_used = self.draw_mode
        self.reset_interactive_state()

        if mode_used == "LINE" and len(pts) >= 2:
            part_count = 0
            total_len = 0.0
            for i in range(len(pts) - 1):
                seg_geom = QgsGeometry.fromPolylineXY([pts[i], pts[i + 1]])
                total_len += seg_geom.length()
                self.add_geom_to_layer(layer, seg_geom, refresh_now=False)
                part_count += 1
            rebuild_schema_free_renderer(layer, self.iface)
            layer.triggerRepaint()
            self.canvas.refresh()
            self.log(f"LINE finished -> Saved as {part_count} exploded individual part(s) (Total = {total_len:.4f} m).")

        elif len(pts) >= 2:
            geom = QgsGeometry.fromPolylineXY(pts)
            self.add_geom_to_layer(layer, geom)
            self.log(f"PLINE finished ({len(pts)-1} connected segment(s), Total = {geom.length():.4f} m).")

        else:
            self.log(f"{mode_used} closed.")

    def cmd_circle(self):
        self._record_recent_command("C")
        layer = self.get_or_create_layer("LineString")
        if not layer:
            return

        self.target_cad_layer = layer
        self.draw_mode = "CIRCLE"
        self.temp_points = []
        self.active_circle_preview = None
        self.rubber_band = QgsRubberBand(self.canvas, QgsWkbTypes.LineGeometry)
        self.rubber_band.setColor(QColor("#00ffff"))
        self.rubber_band.setWidth(2)

        self.hud.configure_fields("UCS X(m):", show_second=True, label2="Y(m):")

        self.current_tool = InteractiveCADMapTool(
            self,
            on_click_cb=self._circle_click,
            on_move_cb=self._circle_move,
            on_cells_cb=self._circle_cells_entered,
            use_ucs_ortho=True
        )
        self.canvas.setMapTool(self.current_tool)
        self.log(f"CIRCLE (C) [{self.active_unit}, {CIRCLE_SEGMENTS} smooth segs]: Click CENTER point on map...")

    def _circle_move(self, pt):
        if len(self.temp_points) == 0:
            ux, uy = self.world_to_ucs(pt)
            self.hud.update_live(f"{ux:.2f}", f"{uy:.2f}", auto_focus=True)
        elif len(self.temp_points) == 1 and is_qt_alive(self.rubber_band):
            c = self.temp_points[0]
            r_m = math.hypot(pt.x() - c.x(), pt.y() - c.y())
            r_unit = self.from_utm_metres(r_m)
            self.hud.update_live(f"{r_unit:.3f}", "", auto_focus=True, metres_note=self.format_metres_note(r_m))
            if r_m > 0:
                self.active_circle_preview = (c, r_m)
                self.rubber_band.setToGeometry(QgsGeometry.fromPolylineXY(self.make_circle_points(c, r_m, CIRCLE_SEGMENTS)), None)

    def _circle_click(self, pt, btn):
        if len(self.temp_points) == 0:
            self.temp_points.append(pt)
            u_short = self.get_unit_info()["short"]
            self.hud.configure_fields(f"Radius({u_short}):", show_second=False)
            self.log(f"CIRCLE: Type Radius in {self.active_unit} + Enter, OR click radius point...")
        elif len(self.temp_points) == 1:
            c = self.temp_points[0]
            r_m = math.hypot(pt.x() - c.x(), pt.y() - c.y())
            if r_m > 0:
                self._commit_circle(c, r_m)

    def _circle_cells_entered(self, v1_str, v2_str, v3_str, cursor_pt):
        if len(self.temp_points) == 0:
            try:
                self._circle_click(self.ucs_to_world(eval_math_expr(v1_str), eval_math_expr(v2_str)), Qt.LeftButton)
            except ValueError:
                pass
        elif len(self.temp_points) == 1:
            try:
                r_user = eval_math_expr(v1_str)
                if r_user > 0:
                    r_m = self.to_utm_metres(r_user)
                    self._commit_circle(self.temp_points[0], r_m, r_user)
            except ValueError as e:
                self.log(f"Invalid radius expression: {e}")

    def _commit_circle(self, center_pt, radius_m, user_val=None):
        layer = self.target_cad_layer
        u_short = self.get_unit_info()["short"]
        self.reset_interactive_state()
        ring = self.make_circle_points(center_pt, radius_m, CIRCLE_SEGMENTS)
        geom = QgsGeometry.fromPolylineXY(ring)
        self.add_geom_to_layer(layer, geom)
        if user_val is not None and self.active_unit == "Gunter Links (lk)":
            mlk_val = gunter_to_metric_links(user_val)
            self.log(f"CIRCLE created: {user_val:.3f} lk -> {mlk_val:.3f} mlk ({radius_m:.4f} m Radius).")
        elif user_val is not None and self.active_unit == "Metric Links (mlk)":
            self.log(f"CIRCLE created: {user_val:.3f} mlk (unchanged) = {radius_m:.4f} m Radius.")
        elif user_val is not None and self.active_unit != "Metres (m)":
            self.log(f"CIRCLE created: {user_val:.3f} {u_short} = {radius_m:.4f} m Radius.")
        else:
            self.log(f"CIRCLE created: Radius = {radius_m:.4f} m.")

    def get_active_editable_with_selection(self, cmd_name):
        layer = self.iface.activeLayer()
        if not isinstance(layer, QgsVectorLayer):
            self.log(f"{cmd_name}: Select a layer first.")
            return None
        if layer.readOnly():
            self.log(f"{cmd_name}: Active layer is LOCKED.")
            return None
        if not layer.isEditable():
            layer.startEditing()
        if layer.selectedFeatureCount() == 0:
            self.log(f"{cmd_name}: Select object(s) on map first using Select tool, then run {cmd_name}.")
            self.iface.actionSelect().trigger()
            return None
        return layer

    def cmd_select(self):
        self.iface.actionSelect().trigger()
        self.log("SELECT: Click or drag window on map to select specific line(s)/object(s).")

    def cmd_copy(self):
        self._record_recent_command("CO")
        layer = self.get_active_editable_with_selection("COPY")
        if not layer:
            return
        u_short = self.get_unit_info()["short"]
        dx_u, ok1 = QInputDialog.getDouble(self.iface.mainWindow(), "COPY (CO)", f"Displacement X ({u_short}, or 0 for interactive):", 0.0, -10000000, 10000000, 3)
        if not ok1:
            return
        dy_u, ok2 = QInputDialog.getDouble(self.iface.mainWindow(), "COPY (CO)", f"Displacement Y ({u_short}, or 0 for interactive):", 0.0, -10000000, 10000000, 3)
        if not ok2:
            return
        dx_m = self.to_utm_metres(dx_u)
        dy_m = self.to_utm_metres(dy_u)
        count = 0
        for f in layer.selectedFeatures():
            g = QgsGeometry(f.geometry())
            g.translate(dx_m, dy_m)
            nf = QgsFeature(layer.fields())
            nf.setAttributes(f.attributes())
            nf.setGeometry(g)
            layer.addFeature(nf)
            count += 1
        self.canvas.refresh()
        if dx_m == 0 and dy_m == 0:
            self.iface.actionMoveFeature().trigger()
            self.log("COPY: Duplicated in place — drag copy to new location.")
        else:
            self.log(f"COPY: Copied {count} object(s) by ({dx_m:.3f} m, {dy_m:.3f} m).")

    def cmd_stretch(self):
        self._record_recent_command("S")
        if self.get_or_create_layer():
            self.log("STRETCH / VERTEX (S): Click vertex or edge to stretch.")
            self.iface.actionVertexTool().trigger()

    def cmd_explode(self):
        self._record_recent_command("X")
        layer = self.get_active_editable_with_selection("EXPLODE")
        if not layer:
            return
        for feat in layer.selectedFeatures():
            geom = feat.geometry()
            pts = []
            if geom.isMultipart():
                for part in (geom.asMultiPolyline() if geom.type() == QgsWkbTypes.LineGeometry else [p[0] for p in geom.asMultiPolygon()]):
                    pts.extend(part)
            else:
                pts = geom.asPolyline() if geom.type() == QgsWkbTypes.LineGeometry else (geom.asPolygon()[0] if geom.asPolygon() else [])
            for i in range(len(pts) - 1):
                seg = QgsGeometry.fromPolylineXY([pts[i], pts[i + 1]])
                nf = QgsFeature(layer.fields())
                nf.setAttributes(feat.attributes())
                nf.setGeometry(seg)
                layer.addFeature(nf)
            layer.deleteFeature(feat.id())
        self.canvas.refresh()
        self.log("EXPLODE (X): Exploded into individual segments.")

    def cmd_erase(self):
        self._record_recent_command("E")
        layer = self.get_active_editable_with_selection("ERASE")
        if layer:
            layer.deleteSelectedFeatures()
            self.canvas.refresh()
            self.log("ERASE (E): Deleted selected objects.")

    def cmd_ortho(self):
        self.ortho_mode = not self.ortho_mode
        if is_qt_alive(self.cmd_dock):
            self.cmd_dock.ortho_btn.setText(f"ORTHO (F8): {'ON' if self.ortho_mode else 'OFF'}")
            if self.ortho_mode:
                self.cmd_dock.ortho_btn.setStyleSheet("background-color: #2f855a; color: #ffffff; border: 1px solid #48bb78; padding: 2px 6px; font-size: 10px; font-weight: bold;")
            else:
                self.cmd_dock.ortho_btn.setStyleSheet("background-color: #2d2d30; color: #cccccc; border: 1px solid #454545; padding: 2px 6px; font-size: 10px;")
        self.log(f"ORTHO (F8): {'ON (90° Lock)' if self.ortho_mode else 'OFF (100% Free-Hand)'}")

    def cmd_osnap(self):
        cfg = QgsProject.instance().snappingConfig()
        new_state = not cfg.enabled()
        cfg.setEnabled(new_state)
        cfg.setMode(QgsSnappingConfig.AllLayers)
        if hasattr(QgsSnappingConfig, "MiddleOfSegmentFlag"):
            cfg.setTypeFlag(
                QgsSnappingConfig.VertexFlag |
                QgsSnappingConfig.MiddleOfSegmentFlag |
                QgsSnappingConfig.SegmentFlag
            )
        else:
            cfg.setType(QgsSnappingConfig.VertexAndSegment)
        cfg.setTolerance(15)
        cfg.setUnits(QgsTolerance.Pixels)
        QgsProject.instance().setSnappingConfig(cfg)
        self._update_osnap_button(new_state)
        self.log(f"OSNAP (F3): {'ON (Endpoint, Midpoint, Segment)' if new_state else 'OFF'}")

    def cmd_layiso(self):
        active = self.iface.activeLayer()
        if not active:
            return
        root = QgsProject.instance().layerTreeRoot()
        self.previous_layer_vis.clear()
        for lyr in QgsProject.instance().mapLayers().values():
            node = root.findLayer(lyr.id())
            if node:
                self.previous_layer_vis[lyr.id()] = node.isVisible()
                node.setItemVisibilityChecked(lyr.id() == active.id())
        self.log(f"LAYISO: Isolated '{active.name()}'. Type LAYUNISO to restore.")

    def cmd_layuniso(self):
        root = QgsProject.instance().layerTreeRoot()
        for lid, vis in self.previous_layer_vis.items():
            node = root.findLayer(lid)
            if node:
                node.setItemVisibilityChecked(vis)
        self.log("LAYUNISO: Restored all layer visibility states.")

    def cmd_layfrz(self):
        active = self.iface.activeLayer()
        root = QgsProject.instance().layerTreeRoot()
        if active:
            node = root.findLayer(active.id())
            if node:
                node.setItemVisibilityChecked(False)
                self.log(f"LAYFRZ: Layer '{active.name()}' frozen.")

    def cmd_laylck(self):
        active = self.iface.activeLayer()
        if isinstance(active, QgsVectorLayer):
            if active.isEditable():
                active.commitChanges()
            active.setReadOnly(True)
            self.log(f"LAYLCK: Layer '{active.name()}' LOCKED.")

    def cmd_layulk(self):
        active = self.iface.activeLayer()
        if isinstance(active, QgsVectorLayer):
            active.setReadOnly(False)
            self.log(f"LAYULK: Layer '{active.name()}' UNLOCKED.")

    def cmd_zoom_extents(self):
        self.iface.actionZoomFullExtent().trigger()
        self.log("ZOOM EXTENTS (ZE): Fitted all layers to screen.")

    def cmd_zoom_window(self):
        self.iface.actionZoomIn().trigger()
        self.log("ZOOM WINDOW (Z): Drag box on map to zoom.")

    def cmd_zoom_prev(self):
        self.iface.actionZoomLast().trigger()
        self.log("ZOOM PREVIOUS (ZP): Returned to previous view.")

    def cmd_pan(self):
        self.iface.actionPan().trigger()
        self.log("PAN (P): Drag canvas to pan.")

    def cmd_regen(self):
        self.canvas.refreshAllLayers()
        self.draw_ucs_triad()
        self.log("REGEN (RE): Regenerated display.")

    def cmd_plot(self):
        self.iface.actionNewPrintLayout().trigger()
        self.log("PLOT / LAYOUT: Opened Print Layout Manager.")

    def cmd_undo(self):
        self.iface.actionUndo().trigger()
        self.log("UNDO")

    def cmd_redo(self):
        self.iface.actionRedo().trigger()
        self.log("REDO")

    def toggle_layer_manager(self):
        if not is_qt_alive(self.layer_dock):
            self.layer_dock = CADLayerDock(self)
            self.iface.addDockWidget(Qt.RightDockWidgetArea, self.layer_dock)
        self.layer_dock.refresh_layers()
        self.layer_dock.setVisible(not self.layer_dock.isVisible())

    def toggle_command_bar(self, force_show=False):
        if not is_qt_alive(self.cmd_dock):
            self.cmd_dock = CADCommandDock(self)
            self.iface.addDockWidget(Qt.BottomDockWidgetArea, self.cmd_dock)
        if force_show:
            self.cmd_dock.setVisible(True)
        else:
            self.cmd_dock.setVisible(not self.cmd_dock.isVisible())


class CADCommandBarDock(QDockWidget):
    """Single QAD-style horizontal command bar docked at the top when AutoCAD Workspace is ON."""
    def __init__(self, plugin):
        super().__init__("AutoCAD Commands", plugin.iface.mainWindow())
        self.setTitleBarWidget(QWidget())
        self.plugin = plugin

        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFixedHeight(40)
        scroll.setVerticalScrollBarPolicy(Qt.ScrollBarAlwaysOff)
        scroll.setHorizontalScrollBarPolicy(Qt.ScrollBarAsNeeded)
        scroll.setStyleSheet("""
            QScrollArea { border: 1px solid #3c3c3c; background: #252526; }
            QPushButton { background: #333337; color: #f1f1f1; border: 1px solid #525257; padding: 2px 7px; border-radius: 2px; font-size: 11px; font-weight: 500; }
            QPushButton:hover { background: #007acc; border-color: #3399ff; color: #ffffff; }
            QComboBox { background: #1e1e1e; color: #00ffff; border: 1px solid #007acc; padding: 2px 6px; font-size: 11px; font-weight: bold; }
            QLabel { color: #9cdcfe; font-size: 11px; font-weight: bold; padding: 0 3px; }
        """)

        bar_w = QWidget()
        bar_w.setStyleSheet("background: #252526;")
        hl = QHBoxLayout(bar_w)
        hl.setContentsMargins(4, 2, 4, 2)
        hl.setSpacing(3)

        all_cmds = [
            ("↖ Select", plugin.cmd_select, None),
            ("╱ Line (L)", plugin.cmd_line, "L"),
            ("⌇ Pline (PL)", plugin.cmd_pline, "PL"),
            ("◯ Circle (C)", plugin.cmd_circle, "C"),
            ("⬡ Area (AA)", plugin.cmd_area, "AA"),
            ("• Point (PO)", plugin.cmd_point, "PO"),
            ("⧉ Copy (CO)", plugin.cmd_copy, "CO"),
            ("⤢ Stretch (S)", plugin.cmd_stretch, "S"),
            ("💥 Explode (X)", plugin.cmd_explode, "X"),
            ("🗑 Erase (E)", plugin.cmd_erase, "E"),
            ("⛓ Gunter Links (lk)", plugin.cmd_gunter_links, None),
            ("📏 Metric Links (mlk)", plugin.cmd_metric_links, None),
            ("🦶 Feet (0.3048m)", plugin.cmd_feet_unit, None),
            ("📐 Metres (1.0m)", plugin.cmd_metres_unit, None),
            ("📐 UCS", plugin.cmd_ucs, "UCS"),
            ("🌐 UCS World", plugin.cmd_ucs_world, None),
            ("🔍 ZE", plugin.cmd_zoom_extents, None),
            ("🔎 Zoom (Z)", plugin.cmd_zoom_window, None),
            ("↩ ZP", plugin.cmd_zoom_prev, None),
            ("✋ Pan (P)", plugin.cmd_pan, None),
            ("🔄 Regen (RE)", plugin.cmd_regen, None),
            ("🖨 Plot", plugin.cmd_plot, None),
            ("↶ Undo", plugin.cmd_undo, None),
            ("↷ Redo", plugin.cmd_redo, None),
            ("👁 LayIso", plugin.cmd_layiso, None),
            ("👁‍🗨 LayUniso", plugin.cmd_layuniso, None),
            ("❄ LayFrz", plugin.cmd_layfrz, None),
            ("🔒 LayLck", plugin.cmd_laylck, None),
            ("🔓 LayUlk", plugin.cmd_layulk, None),
        ]

        for label, fn, code in all_cmds:
            b = QPushButton(label)
            b.clicked.connect(lambda _, f=fn, c=code: self.plugin.safe_run(f, cmd_code=c))
            hl.addWidget(b)

        hl.addWidget(QLabel("Linetype:"))
        self.ltype_combo = QComboBox()
        self.ltype_combo.addItems(list(ISO_LINETYPES.keys()))
        self.ltype_combo.activated[str].connect(plugin.set_active_linetype)
        hl.addWidget(self.ltype_combo)

        self.color_btn = QPushButton("🎨 Color (COL)")
        self.color_btn.setStyleSheet("background-color: #ffffff; color: #000000; font-weight: bold; font-size: 11px; padding: 2px 7px;")
        self.color_btn.clicked.connect(lambda: plugin.safe_run(plugin.cmd_color, cmd_code="COL"))
        hl.addWidget(self.color_btn)

        hl.addStretch(1)
        scroll.setWidget(bar_w)
        self.setWidget(scroll)


class CADCommandDock(QDockWidget):
    def __init__(self, plugin):
        super().__init__("AutoCAD Command Line", plugin.iface.mainWindow())
        self.plugin = plugin
        widget = QWidget()
        widget.setStyleSheet("background-color: #1e1e1e; color: #dcdcdc; font-family: Consolas, monospace; font-size: 10px;")
        layout = QVBoxLayout()
        layout.setContentsMargins(4, 2, 4, 2)
        layout.setSpacing(2)

        self.log_box = QTextEdit()
        self.log_box.setReadOnly(True)
        self.log_box.setMaximumHeight(38)
        self.log_box.setStyleSheet("background-color: #141414; color: #9cdcfe; border: 1px solid #3c3c3c; font-size: 11px;")
        layout.addWidget(self.log_box)

        bar = QHBoxLayout()
        bar.setSpacing(4)
        lbl = QLabel("Command:")
        lbl.setStyleSheet("font-weight: bold; color: #ffffff; font-size: 11px;")

        self.input = QLineEdit()
        self.input.setStyleSheet("background-color: #252526; color: #ffffff; border: 1px solid #007acc; padding: 2px 4px; font-size: 12px;")
        self.input.setPlaceholderText("Type command or Right-Click map (L, PL, C, AA, PO, UCS, GL, ML, FT, COL, LT, LA, ZE)...")
        self.input.returnPressed.connect(self.execute_input)
        self.input.textChanged.connect(self.on_text_changed)

        self.cmd_map = self.build_command_map()
        completer = QCompleter(sorted(self.cmd_map.keys()))
        completer.setCaseSensitivity(Qt.CaseInsensitive)
        self.input.setCompleter(completer)

        bar.addWidget(lbl)
        bar.addWidget(self.input)

        self.unit_combo = QComboBox()
        self.unit_combo.setStyleSheet("background-color: #1e3a5f; color: #00ffff; border: 1px solid #00a8ff; padding: 2px 6px; font-size: 10px; font-weight: bold;")
        self.unit_combo.addItems(list(SURVEY_UNITS.keys()))
        self.unit_combo.activated[str].connect(plugin.set_survey_unit)
        bar.addWidget(self.unit_combo)

        self.ucs_btn = QPushButton("UCS: WORLD")
        self.ucs_btn.setStyleSheet("background-color: #2d2d30; color: #cccccc; border: 1px solid #454545; padding: 2px 6px; font-size: 10px;")
        self.ucs_btn.clicked.connect(lambda: plugin.safe_run(plugin.cmd_ucs, cmd_code="UCS"))
        bar.addWidget(self.ucs_btn)

        self.ortho_btn = QPushButton("ORTHO (F8): ON")
        self.ortho_btn.setStyleSheet("background-color: #2f855a; color: #ffffff; border: 1px solid #48bb78; padding: 2px 6px; font-size: 10px; font-weight: bold;")
        self.ortho_btn.clicked.connect(lambda: plugin.cmd_ortho())
        bar.addWidget(self.ortho_btn)

        self.osnap_btn = QPushButton("OSNAP (F3): ON")
        self.osnap_btn.setStyleSheet("background-color: #2b6cb0; color: #ffffff; border: 1px solid #63b3ed; padding: 2px 6px; font-size: 10px; font-weight: bold;")
        self.osnap_btn.clicked.connect(lambda: plugin.cmd_osnap())
        bar.addWidget(self.osnap_btn)

        for label, fn, code in [("COLOR (COL)", plugin.cmd_color, "COL"), ("LTYPE (LT)", plugin.cmd_ltype, "LT"), ("LAYERS (LA)", plugin.toggle_layer_manager, "LA")]:
            b = QPushButton(label)
            b.setStyleSheet("background-color: #2d2d30; color: #cccccc; border: 1px solid #454545; padding: 2px 6px; font-size: 10px;")
            b.clicked.connect(lambda _, f=fn, c=code: plugin.safe_run(f, cmd_code=c))
            bar.addWidget(b)

        layout.addLayout(bar)
        widget.setLayout(layout)
        self.setWidget(widget)

    def append_log(self, text):
        if is_qt_alive(self.log_box):
            self.log_box.append(f"> {text}")
            self.log_box.verticalScrollBar().setValue(self.log_box.verticalScrollBar().maximum())

    def on_text_changed(self, text):
        if text.endswith(" ") and len(text.strip()) > 0:
            self.execute_input()

    def execute_input(self):
        raw = self.input.text().strip().upper()
        self.input.clear()
        if not raw:
            raw = self.plugin.last_command
            self.append_log(f"Repeating last command: {raw}")
        if raw in self.cmd_map:
            self.plugin._record_recent_command(raw)
            self.plugin.safe_run(self.cmd_map[raw], cmd_code=raw)
        else:
            self.append_log(f"Unknown command '{raw}'.")

    def build_command_map(self):
        p = self.plugin
        return {
            "L": p.cmd_line, "LINE": p.cmd_line,
            "PL": p.cmd_pline, "PLINE": p.cmd_pline,
            "C": p.cmd_circle, "CIRCLE": p.cmd_circle,
            "A": p.cmd_pline, "ARC": p.cmd_pline,
            "AA": p.cmd_area, "AREA": p.cmd_area,
            "PO": p.cmd_point, "POINT": p.cmd_point,
            "CO": p.cmd_copy, "CP": p.cmd_copy, "COPY": p.cmd_copy,
            "S": p.cmd_stretch, "STRETCH": p.cmd_stretch, "PEDIT": p.cmd_stretch,
            "X": p.cmd_explode, "EXPLODE": p.cmd_explode,
            "E": p.cmd_erase, "ERASE": p.cmd_erase,
            "COL": p.cmd_color, "COLOR": p.cmd_color, "COLOUR": p.cmd_color,
            "LT": p.cmd_ltype, "LTYPE": p.cmd_ltype, "LINETYPE": p.cmd_ltype,
            "LA": p.toggle_layer_manager, "LAYER": p.toggle_layer_manager,
            "LAYISO": p.cmd_layiso,
            "LAYUNISO": p.cmd_layuniso,
            "LAYFRZ": p.cmd_layfrz,
            "LAYLCK": p.cmd_laylck,
            "LAYULK": p.cmd_layulk,
            "UCS": p.cmd_ucs,
            "UCSW": p.cmd_ucs_world, "PLAN": p.cmd_ucs_world, "WCS": p.cmd_ucs_world,
            "F8": p.cmd_ortho, "ORTHO": p.cmd_ortho, "DSETTINGS": p.cmd_ortho,
            "F3": p.cmd_osnap, "OSNAP": p.cmd_osnap,
            "UN": p.cmd_units, "UNITS": p.cmd_units,
            "GL": p.cmd_gunter_links, "GUNTER": p.cmd_gunter_links, "LINKS": p.cmd_gunter_links,
            "ML": p.cmd_metric_links, "METRICLINKS": p.cmd_metric_links,
            "FT": p.cmd_feet_unit, "FEET": p.cmd_feet_unit,
            "MT": p.cmd_metres_unit, "METRES": p.cmd_metres_unit,
            "Z": p.cmd_zoom_window, "ZOOM": p.cmd_zoom_window,
            "ZE": p.cmd_zoom_extents,
            "ZP": p.cmd_zoom_prev,
            "P": p.cmd_pan, "PAN": p.cmd_pan,
            "RE": p.cmd_regen, "REGEN": p.cmd_regen, "REGENALL": p.cmd_regen,
            "PLOT": p.cmd_plot, "LAYOUT": p.cmd_plot, "PAGESETUP": p.cmd_plot,
            "U": p.cmd_undo, "UNDO": p.cmd_undo,
            "REDO": p.cmd_redo,
        }


class CADLayerDock(QDockWidget):
    def __init__(self, plugin):
        super().__init__("AutoCAD Layer Properties Manager (LA)", plugin.iface.mainWindow())
        self.plugin = plugin
        self.iface = plugin.iface
        widget = QWidget()
        widget.setStyleSheet("background-color: #252526; color: #dcdcdc; font-size: 10px;")
        layout = QVBoxLayout()
        layout.setContentsMargins(4, 3, 4, 3)
        layout.setSpacing(3)

        top = QHBoxLayout()
        top.setSpacing(3)
        for label, cb in [("+ New Layer", self.create_layer), ("Isolate", plugin.cmd_layiso), ("Unisolate", plugin.cmd_layuniso), ("Refresh", self.refresh_layers)]:
            b = QPushButton(label)
            b.setStyleSheet("background-color: #333337; color: #ffffff; border: 1px solid #4d4d50; padding: 2px 6px; font-size: 10px;")
            b.clicked.connect(cb)
            top.addWidget(b)
        layout.addLayout(top)

        self.table = QTableWidget()
        self.table.setStyleSheet("background-color: #1e1e1e; color: #ffffff; gridline-color: #3c3c3c; font-size: 10px;")
        self.table.setColumnCount(7)
        self.table.setHorizontalHeaderLabels(["Current", "Layer Name", "On/Freeze", "Lock", "Selected Color", "Selected Linetype", "Width"])
        self.table.horizontalHeader().setSectionResizeMode(1, QHeaderView.Stretch)
        layout.addWidget(self.table)

        widget.setLayout(layout)
        self.setWidget(widget)

    def create_layer(self):
        name, ok = QInputDialog.getText(self, "New Layer", "Layer Name:")
        if not ok or not name.strip():
            return
        gtype, ok2 = QInputDialog.getItem(self, "Geometry", "Type:", ["LineString", "Point"], 0, False)
        if not ok2:
            return
        crs = QgsProject.instance().crs().authid() or "EPSG:3857"
        lyr = QgsVectorLayer(f"{gtype}?crs={crs}", name.strip(), "memory")
        lyr.setCustomProperty("acad_base_color", "#ffffff")
        rebuild_schema_free_renderer(lyr, self.iface)
        QgsProject.instance().addMapLayer(lyr)
        self.iface.setActiveLayer(lyr)
        self.refresh_layers()

    def refresh_layers(self):
        if not is_qt_alive(self.table):
            return
        root = QgsProject.instance().layerTreeRoot()
        layers = list(QgsProject.instance().mapLayers().values())
        active = self.iface.activeLayer()
        self.table.setRowCount(0)

        for row, layer in enumerate(layers):
            self.table.insertRow(row)
            is_cur = active and layer.id() == active.id()
            b_cur = QPushButton("✔" if is_cur else "Set")
            b_cur.clicked.connect(lambda _, l=layer: self.set_current(l))
            self.table.setCellWidget(row, 0, b_cur)

            self.table.setItem(row, 1, QTableWidgetItem(layer.name()))

            node = root.findLayer(layer.id())
            b_vis = QPushButton("ON" if node and node.isVisible() else "FROZEN")
            b_vis.clicked.connect(lambda _, n=node, b=b_vis: self.toggle_vis(n, b))
            self.table.setCellWidget(row, 2, b_vis)

            locked = layer.readOnly() if isinstance(layer, QgsVectorLayer) else True
            b_lck = QPushButton("🔒" if locked else "🔓")
            b_lck.clicked.connect(lambda _, l=layer, b=b_lck: self.toggle_lock(l, b))
            self.table.setCellWidget(row, 3, b_lck)

            b_col = QPushButton("Color")
            b_col.clicked.connect(lambda _, l=layer: self.set_color_for_selected(l))
            self.table.setCellWidget(row, 4, b_col)

            lt_combo = QComboBox()
            lt_combo.setStyleSheet("background-color: #252526; color: #00ffff; font-size: 10px;")
            lt_combo.addItems(list(ISO_LINETYPES.keys()))
            idx = lt_combo.findText(self.plugin.active_linetype)
            if idx >= 0:
                lt_combo.setCurrentIndex(idx)
            lt_combo.activated[str].connect(lambda val, l=layer: self.set_linetype_for_selected(l, val))
            self.table.setCellWidget(row, 5, lt_combo)

            sp = QDoubleSpinBox()
            sp.setRange(0.1, 10.0)
            sp.setSingleStep(0.2)
            sp.setValue(float(layer.customProperty("acad_base_width", 0.46)))
            sp.valueChanged.connect(lambda val, l=layer: self.set_lw(l, val))
            self.table.setCellWidget(row, 6, sp)

    def set_current(self, layer):
        self.iface.setActiveLayer(layer)
        self.refresh_layers()

    def toggle_vis(self, node, btn):
        if node:
            st = not node.isVisible()
            node.setItemVisibilityChecked(st)
            btn.setText("ON" if st else "FROZEN")

    def toggle_lock(self, layer, btn):
        if isinstance(layer, QgsVectorLayer):
            if layer.isEditable():
                layer.commitChanges()
            nl = not layer.readOnly()
            layer.setReadOnly(nl)
            btn.setText("🔒" if nl else "🔓")

    def set_color_for_selected(self, layer):
        if isinstance(layer, QgsVectorLayer):
            c = QColorDialog.getColor()
            if c.isValid():
                hex_col = c.name()
                self.plugin.active_color_hex = hex_col
                count = apply_style_to_selected_or_layer(layer, color_hex=hex_col, iface=self.iface)
                if count > 0:
                    self.plugin.log(f"Changed Color to '{hex_col}' ONLY for {count} selected object(s) in '{layer.name()}'.")
                else:
                    self.plugin.log(f"Changed default Color of '{layer.name()}' to '{hex_col}'.")

    def set_linetype_for_selected(self, layer, ltype_name):
        self.plugin.active_linetype = ltype_name
        count = apply_style_to_selected_or_layer(layer, ltype_name=ltype_name, iface=self.iface)
        if count > 0:
            self.plugin.log(f"Changed Linetype to '{ltype_name}' ONLY for {count} selected object(s).")
        else:
            self.plugin.log(f"No object selected — '{ltype_name}' set for newly drawn objects.")

    def set_lw(self, layer, val):
        if isinstance(layer, QgsVectorLayer):
            layer.setCustomProperty("acad_base_width", val)
            rebuild_schema_free_renderer(layer, self.iface)