import os
import sys
import shutil
import subprocess
import tempfile
import time
from collections import deque
from pathlib import Path

import psutil
from PySide6.QtCore import Qt, QTimer, QSize
from PySide6.QtGui import QColor, QFont, QPainter, QPen
from PySide6.QtWidgets import (
    QApplication, QMainWindow, QWidget, QFrame, QLabel, QPushButton,
    QVBoxLayout, QHBoxLayout, QGridLayout, QStackedWidget, QTableWidget,
    QTableWidgetItem, QHeaderView, QLineEdit, QMessageBox, QProgressBar,
    QScrollArea, QSizePolicy
)

APP_NAME = "Performance"
ACCENT = "#8b5cf6"
BG = "#0b0d14"
PANEL = "#131722"
MUTED = "#8992a8"
TEXT = "#eef0f7"
GREEN = "#39d98a"
ORANGE = "#ffb454"
RED = "#ff647c"


def fmt_bytes(value):
    value = float(value or 0)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024 or unit == "TB":
            return f"{value:.1f} {unit}"
        value /= 1024
    return f"{value:.1f} TB"


class Sparkline(QWidget):
    def __init__(self, color=ACCENT, parent=None):
        super().__init__(parent)
        self.values = deque([0] * 40, maxlen=60)
        self.color = QColor(color)
        self.setMinimumHeight(65)
        self.setSizePolicy(QSizePolicy.Expanding, QSizePolicy.Fixed)

    def push(self, value):
        self.values.append(max(0, min(100, float(value))))
        self.update()

    def paintEvent(self, event):
        p = QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        rect = self.rect().adjusted(2, 5, -2, -5)
        if len(self.values) < 2:
            return
        points = list(self.values)
        path = []
        for i, val in enumerate(points):
            x = rect.left() + i * rect.width() / (len(points) - 1)
            y = rect.bottom() - (val / 100) * rect.height()
            path.append((x, y))
        pen = QPen(self.color, 2)
        p.setPen(pen)
        for i in range(1, len(path)):
            p.drawLine(int(path[i-1][0]), int(path[i-1][1]),
                       int(path[i][0]), int(path[i][1]))


class MetricCard(QFrame):
    def __init__(self, title, color=ACCENT):
        super().__init__()
        self.setObjectName("panel")
        self.color = color
        layout = QVBoxLayout(self)
        layout.setContentsMargins(18, 15, 18, 13)
        top = QHBoxLayout()
        self.title = QLabel(title.upper())
        self.title.setObjectName("eyebrow")
        self.status = QLabel("LIVE")
        self.status.setStyleSheet(f"color:{color};font-size:10px;font-weight:800;")
        top.addWidget(self.title)
        top.addStretch()
        top.addWidget(self.status)
        layout.addLayout(top)
        self.value = QLabel("—")
        self.value.setObjectName("metric")
        layout.addWidget(self.value)
        self.detail = QLabel("En attente des mesures")
        self.detail.setObjectName("muted")
        layout.addWidget(self.detail)
        self.chart = Sparkline(color)
        layout.addWidget(self.chart)

    def update_metric(self, value, detail, history_value=None):
        self.value.setText(value)
        self.detail.setText(detail)
        if history_value is not None:
            self.chart.push(history_value)


class Dashboard(QWidget):
    def __init__(self, app):
        super().__init__()
        self.app = app
        root = QVBoxLayout(self)
        root.setContentsMargins(28, 24, 28, 24)
        root.setSpacing(18)
        header = QHBoxLayout()
        title_box = QVBoxLayout()
        title = QLabel("Vue d'ensemble")
        title.setObjectName("pageTitle")
        subtitle = QLabel("Surveillance en direct de votre machine")
        subtitle.setObjectName("muted")
        title_box.addWidget(title)
        title_box.addWidget(subtitle)
        header.addLayout(title_box)
        header.addStretch()
        self.live = QLabel("●  SYSTEME EN DIRECT")
        self.live.setStyleSheet(f"color:{GREEN};font-size:11px;font-weight:800;")
        header.addWidget(self.live, 0, Qt.AlignVCenter)
        root.addLayout(header)

        grid = QGridLayout()
        grid.setSpacing(14)
        self.cpu = MetricCard("Processeur", ACCENT)
        self.ram = MetricCard("Memoire vive", "#22c8e5")
        self.disk = MetricCard("Stockage", "#39d98a")
        self.net = MetricCard("Reseau", "#ffb454")
        grid.addWidget(self.cpu, 0, 0)
        grid.addWidget(self.ram, 0, 1)
        grid.addWidget(self.disk, 1, 0)
        grid.addWidget(self.net, 1, 1)
        root.addLayout(grid)

        lower = QHBoxLayout()
        lower.setSpacing(14)
        self.gpu_panel = QFrame()
        self.gpu_panel.setObjectName("panel")
        gl = QVBoxLayout(self.gpu_panel)
        gl.setContentsMargins(18, 16, 18, 16)
        gt = QLabel("CARTE GRAPHIQUE")
        gt.setObjectName("eyebrow")
        self.gpu_value = QLabel("GPU non detecte")
        self.gpu_value.setObjectName("metricSmall")
        self.gpu_detail = QLabel("Detection NVIDIA via nvidia-smi")
        self.gpu_detail.setObjectName("muted")
        gl.addWidget(gt)
        gl.addWidget(self.gpu_value)
        gl.addWidget(self.gpu_detail)
        gl.addStretch()
        self.system_panel = QFrame()
        self.system_panel.setObjectName("panel")
        sl = QVBoxLayout(self.system_panel)
        sl.setContentsMargins(18, 16, 18, 16)
        st = QLabel("SYSTEME")
        st.setObjectName("eyebrow")
        self.system_info = QLabel("Windows")
        self.system_info.setObjectName("metricSmall")
        self.system_detail = QLabel(f"{psutil.cpu_count(logical=True) or '?'} threads logiques")
        self.system_detail.setObjectName("muted")
        sl.addWidget(st)
        sl.addWidget(self.system_info)
        sl.addWidget(self.system_detail)
        sl.addStretch()
        lower.addWidget(self.gpu_panel, 1)
        lower.addWidget(self.system_panel, 1)
        root.addLayout(lower)
        root.addStretch()

    def refresh(self):
        cpu = psutil.cpu_percent(interval=None)
        vm = psutil.virtual_memory()
        root = Path(os.environ.get("SystemDrive", "C:") + "\\")
        try:
            du = psutil.disk_usage(str(root))
            disk_text = f"{du.percent:.0f}%"
            disk_detail = f"{fmt_bytes(du.used)} utilises sur {fmt_bytes(du.total)}"
            disk_pct = du.percent
        except Exception:
            disk_text, disk_detail, disk_pct = "N/D", "Disque indisponible", 0
        net = psutil.net_io_counters()
        now = time.monotonic()
        previous = getattr(self, "_net_previous", (now, net.bytes_sent, net.bytes_recv))
        elapsed = max(now - previous[0], 0.001)
        up = (net.bytes_sent - previous[1]) / elapsed
        down = (net.bytes_recv - previous[2]) / elapsed
        self._net_previous = (now, net.bytes_sent, net.bytes_recv)
        self.cpu.update_metric(f"{cpu:.0f}%", f"{psutil.cpu_count() or '?'} coeurs logiques", cpu)
        self.ram.update_metric(f"{vm.percent:.0f}%", f"{fmt_bytes(vm.used)} / {fmt_bytes(vm.total)}", vm.percent)
        self.disk.update_metric(disk_text, disk_detail, disk_pct)
        self.net.update_metric(f"↓ {fmt_bytes(down)}/s", f"↑ {fmt_bytes(up)}/s", min(down / (10 * 1024 * 1024) * 100, 100))
        self.system_info.setText(f"{psutil.cpu_count(logical=False) or '?'} coeurs physiques")
        uptime_seconds = max(0, int(time.time() - psutil.boot_time()))
        hours, remainder = divmod(uptime_seconds, 3600)
        days, hours = divmod(hours, 24)
        uptime = f"{days} j {hours} h" if days else f"{hours} h {remainder // 60} min"
        self.system_detail.setText(f"{psutil.cpu_count(logical=True) or '?'} threads logiques · actif depuis {uptime}")
        gpu = self.app.read_gpu()
        if gpu:
            self.gpu_value.setText(gpu[0])
            self.gpu_detail.setText(gpu[1])
        else:
            self.gpu_value.setText("Non disponible")
            self.gpu_detail.setText("GPU NVIDIA non expose via nvidia-smi")


class Processes(QWidget):
    def __init__(self, app):
        super().__init__()
        self.app = app
        root = QVBoxLayout(self)
        root.setContentsMargins(28, 24, 28, 24)
        header = QHBoxLayout()
        title_box = QVBoxLayout()
        title = QLabel("Processus")
        title.setObjectName("pageTitle")
        sub = QLabel("Applications et services actifs sur votre PC")
        sub.setObjectName("muted")
        title_box.addWidget(title)
        title_box.addWidget(sub)
        header.addLayout(title_box)
        header.addStretch()
        self.search = QLineEdit()
        self.search.setPlaceholderText("Rechercher un processus…")
        self.search.setFixedWidth(250)
        self.search.textChanged.connect(self.refresh)
        header.addWidget(self.search)
        root.addLayout(header)
        self.table = QTableWidget(0, 4)
        self.table.setHorizontalHeaderLabels(["PROCESSUS", "PID", "CPU", "MEMOIRE"])
        self.table.horizontalHeader().setSectionResizeMode(0, QHeaderView.Stretch)
        for i in range(1, 4):
            self.table.horizontalHeader().setSectionResizeMode(i, QHeaderView.ResizeToContents)
        self.table.verticalHeader().setVisible(False)
        self.table.setSelectionBehavior(QTableWidget.SelectRows)
        self.table.setEditTriggers(QTableWidget.NoEditTriggers)
        self.table.setAlternatingRowColors(True)
        root.addWidget(self.table, 1)
        actions = QHBoxLayout()
        self.count = QLabel("— processus")
        self.count.setObjectName("muted")
        actions.addWidget(self.count)
        actions.addStretch()
        close_btn = QPushButton("Terminer le processus selectionne")
        close_btn.setObjectName("danger")
        close_btn.clicked.connect(self.kill_selected)
        actions.addWidget(close_btn)
        root.addLayout(actions)
        self.refresh()

    def refresh(self):
        query = self.search.text().lower() if hasattr(self, "search") else ""
        rows = []
        for proc in psutil.process_iter(["pid", "name", "memory_info"]):
            try:
                info = proc.info
                name = info.get("name") or "Inconnu"
                if query and query not in name.lower():
                    continue
                cpu = proc.cpu_percent(None)
                mem = info.get("memory_info")
                rows.append((name, info["pid"], cpu, mem.rss if mem else 0))
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                continue
        rows.sort(key=lambda x: x[2], reverse=True)
        self.table.setSortingEnabled(False)
        self.table.setRowCount(min(len(rows), 150))
        for r, (name, pid, cpu, memory) in enumerate(rows[:150]):
            for c, value in enumerate((name, str(pid), f"{cpu:.1f}%", fmt_bytes(memory))):
                item = QTableWidgetItem(value)
                if c == 1:
                    item.setData(Qt.UserRole, pid)
                self.table.setItem(r, c, item)
        self.count.setText(f"{len(rows)} processus · 150 affiches maximum")
        self.table.setSortingEnabled(True)

    def kill_selected(self):
        row = self.table.currentRow()
        if row < 0:
            QMessageBox.information(self, APP_NAME, "Selectionnez d'abord un processus.")
            return
        item = self.table.item(row, 1)
        pid = item.data(Qt.UserRole) if item else None
        name = self.table.item(row, 0).text()
        if not pid:
            return
        answer = QMessageBox.warning(
            self, "Confirmer la fermeture",
            f"Voulez-vous vraiment terminer « {name} » (PID {pid}) ?\\n"
            "Cela peut faire perdre des donnees non enregistrees.",
            QMessageBox.Yes | QMessageBox.No, QMessageBox.No
        )
        if answer != QMessageBox.Yes:
            return
        try:
            psutil.Process(int(pid)).terminate()
            QMessageBox.information(self, APP_NAME, f"Signal de fermeture envoye a {name}.")
            self.refresh()
        except (psutil.NoSuchProcess, psutil.AccessDenied, ValueError) as exc:
            QMessageBox.warning(self, APP_NAME, f"Impossible de fermer ce processus : {exc}")


class Optimizer(QWidget):
    def __init__(self):
        super().__init__()
        root = QVBoxLayout(self)
        root.setContentsMargins(28, 24, 28, 24)
        title = QLabel("Optimisation")
        title.setObjectName("pageTitle")
        root.addWidget(title)
        sub = QLabel("Des outils transparents : rien ne change sans votre confirmation.")
        sub.setObjectName("muted")
        root.addWidget(sub)
        root.addSpacing(8)
        self.add_action(root, "Nettoyer les fichiers temporaires",
                        "Analyse le dossier temporaire de votre compte et propose de supprimer les fichiers accessibles.",
                        "Analyser et nettoyer", self.clean_temp)
        self.add_action(root, "Applications au demarrage",
                        "Ouvre les parametres Windows pour activer ou desactiver les applications de demarrage.",
                        "Ouvrir les parametres", lambda: self.open_uri("ms-settings:startupapps"))
        self.add_action(root, "Nettoyage de disque Windows",
                        "Lance l'utilitaire officiel de nettoyage de disque Windows.",
                        "Ouvrir cleanmgr", lambda: self.run_command(["cleanmgr"]))
        self.add_action(root, "Mode Performances elevees",
                        "Active le profil Windows Hautes performances. Ce profil peut augmenter la consommation electrique et la chaleur.",
                        "Activer le profil", self.high_performance)
        root.addStretch()

    def add_action(self, root, title, description, button_text, callback):
        frame = QFrame()
        frame.setObjectName("panel")
        row = QHBoxLayout(frame)
        row.setContentsMargins(18, 16, 18, 16)
        col = QVBoxLayout()
        t = QLabel(title)
        t.setObjectName("cardTitle")
        d = QLabel(description)
        d.setObjectName("muted")
        d.setWordWrap(True)
        col.addWidget(t)
        col.addWidget(d)
        row.addLayout(col, 1)
        btn = QPushButton(button_text)
        btn.clicked.connect(callback)
        row.addWidget(btn)
        root.addWidget(frame)

    def run_command(self, command):
        try:
            subprocess.Popen(command, shell=False)
        except Exception as exc:
            QMessageBox.warning(self, APP_NAME, f"Impossible de lancer l'outil : {exc}")

    def open_uri(self, uri):
        try:
            os.startfile(uri)
        except Exception as exc:
            QMessageBox.warning(self, APP_NAME, f"Impossible d'ouvrir les parametres : {exc}")

    def clean_temp(self):
        temp = Path(tempfile.gettempdir()).resolve()
        candidates = []
        total = 0
        for item in temp.iterdir():
            try:
                if item.is_file() and not item.is_symlink():
                    size = item.stat().st_size
                    candidates.append(item)
                    total += size
                elif item.is_dir() and not item.is_symlink():
                    candidates.append(item)
            except (OSError, PermissionError):
                continue
        answer = QMessageBox.question(
            self, "Nettoyage temporaire",
            f"{len(candidates)} elements detectes dans :\\n{temp}\\n"
            f"Taille des fichiers directement visibles : {fmt_bytes(total)}.\\n\\n"
            "Les fichiers verrouilles seront ignores. Continuer ?",
            QMessageBox.Yes | QMessageBox.No, QMessageBox.No
        )
        if answer != QMessageBox.Yes:
            return
        removed = 0
        freed = 0
        for item in candidates:
            try:
                if item.is_dir():
                    shutil.rmtree(item)
                else:
                    freed += item.stat().st_size
                    item.unlink()
                removed += 1
            except (OSError, PermissionError):
                continue
        QMessageBox.information(self, APP_NAME,
                                f"Nettoyage termine. {removed} elements supprimes, environ {fmt_bytes(freed)} liberes.")

    def high_performance(self):
        answer = QMessageBox.warning(
            self, "Profil d'alimentation",
            "Le profil Hautes performances peut augmenter la consommation et la temperature. "
            "Vous pourrez revenir au mode Equilibre dans les parametres d'alimentation.\\n\\nContinuer ?",
            QMessageBox.Yes | QMessageBox.No, QMessageBox.No
        )
        if answer != QMessageBox.Yes:
            return
        try:
            result = subprocess.run(
                ["powercfg", "/setactive", "SCHEME_MIN"],
                capture_output=True, text=True, timeout=10, shell=False
            )
            if result.returncode == 0:
                QMessageBox.information(self, APP_NAME, "Profil Hautes performances active.")
            else:
                QMessageBox.warning(self, APP_NAME, "Windows n'a pas pu activer ce profil. "
                                    + (result.stderr.strip() or "Profil indisponible sur ce PC."))
        except Exception as exc:
            QMessageBox.warning(self, APP_NAME, f"Erreur powercfg : {exc}")


class MainWindow(QMainWindow):
    def __init__(self):
        super().__init__()
        self.setWindowTitle("Performance")
        self.resize(1180, 780)
        self.setMinimumSize(900, 620)
        self._gpu_cache = (0, None)
        shell = QWidget()
        shell.setObjectName("shell")
        self.setCentralWidget(shell)
        layout = QHBoxLayout(shell)
        layout.setContentsMargins(0, 0, 0, 0)
        layout.setSpacing(0)

        sidebar = QFrame()
        sidebar.setObjectName("sidebar")
        sidebar.setFixedWidth(218)
        side = QVBoxLayout(sidebar)
        side.setContentsMargins(17, 22, 17, 18)
        brand = QHBoxLayout()
        logo = QLabel("P")
        logo.setObjectName("logo")
        brand.addWidget(logo)
        brand_text = QVBoxLayout()
        name = QLabel("PERFORMANCE")
        name.setObjectName("brand")
        version = QLabel("PC CONTROL CENTER")
        version.setObjectName("brandSub")
        brand_text.addWidget(name)
        brand_text.addWidget(version)
        brand.addLayout(brand_text)
        side.addLayout(brand)
        side.addSpacing(35)
        nav_title = QLabel("ESPACE DE TRAVAIL")
        nav_title.setObjectName("eyebrow")
        side.addWidget(nav_title)
        side.addSpacing(10)
        self.stack = QStackedWidget()
        self.dashboard = Dashboard(self)
        self.processes = Processes(self)
        self.optimizer = Optimizer()
        self.stack.addWidget(self.dashboard)
        self.stack.addWidget(self.processes)
        self.stack.addWidget(self.optimizer)
        self.nav_buttons = []
        for label, index in [("◈   Vue d'ensemble", 0), ("▤   Processus", 1), ("✦   Optimisation", 2)]:
            btn = QPushButton(label)
            btn.setObjectName("nav")
            btn.setCheckable(True)
            btn.clicked.connect(lambda checked=False, i=index: self.navigate(i))
            side.addWidget(btn)
            self.nav_buttons.append(btn)
        self.nav_buttons[0].setChecked(True)
        side.addStretch()
        footer = QLabel("WINDOWS DESKTOP\\nMonitoring local · v0.1.0")
        footer.setObjectName("brandSub")
        side.addWidget(footer)
        layout.addWidget(sidebar)
        layout.addWidget(self.stack, 1)
        self.setStyleSheet(STYLE)
        self.timer = QTimer(self)
        self.timer.timeout.connect(self.refresh)
        self.timer.start(1200)
        psutil.cpu_percent(None)
        self.refresh()

    def navigate(self, index):
        self.stack.setCurrentIndex(index)
        for i, button in enumerate(self.nav_buttons):
            button.setChecked(i == index)
        if index == 1:
            self.processes.refresh()

    def refresh(self):
        self.dashboard.refresh()
        if self.stack.currentIndex() == 1:
            self.processes.refresh()

    def read_gpu(self):
        now = time.monotonic()
        if now - self._gpu_cache[0] < 5:
            return self._gpu_cache[1]
        try:
            result = subprocess.run(
                ["nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu",
                 "--format=csv,noheader,nounits"],
                capture_output=True, text=True, timeout=2, shell=False
            )
            if result.returncode == 0 and result.stdout.strip():
                parts = [x.strip() for x in result.stdout.splitlines()[0].split(",")]
                if len(parts) >= 5:
                    value = (f"{parts[1]}% · {parts[4]} °C",
                             f"{parts[0]} · VRAM {parts[2]} / {parts[3]} MiB")
                    self._gpu_cache = (now, value)
                    return value
        except (OSError, subprocess.SubprocessError):
            pass
        self._gpu_cache = (now, None)
        return None


STYLE = f"""
QWidget {{ background:{BG}; color:{TEXT}; font-family:'Segoe UI'; font-size:13px; }}
QMainWindow {{ background:{BG}; }}
#shell {{ background:{BG}; }}
#sidebar {{ background:#0e111a; border-right:1px solid #222838; }}
#logo {{ background:{ACCENT}; color:white; border-radius:11px; min-width:38px; max-width:38px; min-height:38px; max-height:38px; font-size:22px; font-weight:900; qproperty-alignment:AlignCenter; }}
#brand {{ font-size:14px; font-weight:900; letter-spacing:1px; }}
#brandSub, #muted {{ color:{MUTED}; font-size:11px; }}
#eyebrow {{ color:#9ca6bd; font-size:10px; font-weight:800; letter-spacing:1.2px; }}
#nav {{ text-align:left; padding:12px 12px; border:0; border-radius:8px; color:#aab2c5; background:transparent; font-weight:600; }}
#nav:hover {{ background:#1b2030; color:white; }}
#nav:checked {{ background:#29223e; color:#c7a8ff; border-left:3px solid {ACCENT}; }}
#pageTitle {{ font-size:27px; font-weight:800; }}
#panel {{ background:{PANEL}; border:1px solid #252c3b; border-radius:13px; }}
#metric {{ font-size:34px; font-weight:800; }}
#metricSmall {{ font-size:19px; font-weight:750; }}
#cardTitle {{ font-size:15px; font-weight:750; }}
QPushButton {{ background:{ACCENT}; color:white; border:0; border-radius:8px; padding:10px 14px; font-weight:700; }}
QPushButton:hover {{ background:#9b72ff; }}
QPushButton:pressed {{ background:#7144d2; }}
QPushButton#danger {{ background:#51232e; color:#ff8797; }}
QPushButton#danger:hover {{ background:#713040; }}
QLineEdit {{ background:#0e121c; border:1px solid #30384a; border-radius:8px; padding:10px; color:{TEXT}; }}
QTableWidget {{ background:{PANEL}; alternate-background-color:#171d2a; border:1px solid #252c3b; border-radius:10px; gridline-color:#252c3b; selection-background-color:#352957; }}
QHeaderView::section {{ background:#1a2030; color:#aeb8cc; border:0; padding:10px; font-size:10px; font-weight:800; }}
QTableWidget::item {{ padding:6px; border:0; }}
QScrollBar:vertical {{ background:{BG}; width:8px; }}
QScrollBar::handle:vertical {{ background:#394156; border-radius:4px; min-height:25px; }}
QMessageBox {{ background:{PANEL}; }}
"""


def main():
    app = QApplication(sys.argv)
    app.setApplicationName(APP_NAME)
    app.setFont(QFont("Segoe UI", 10))
    window = MainWindow()
    window.show()
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
