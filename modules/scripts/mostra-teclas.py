"""Quadrinho que mostra a última tecla ou atalho apertado, um de cada vez.

Só desenha: quem lê o teclado é o showmethekey-cli, via pkexec. SIGUSR1 esconde
e mostra o quadrinho sem desligar o leitor, para não pedir a senha de novo.
"""
import json
import os
import signal
import subprocess
import sys

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gio, GLib, Gtk  # noqa: E402

CLI = os.environ["TECLAS_CLI"]
SOME_EM_MS = 1200
MARCA = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "mostra-teclas.oculto")
MODS = {
    "KEY_LEFTMETA": "Super", "KEY_RIGHTMETA": "Super",
    "KEY_LEFTCTRL": "Ctrl", "KEY_RIGHTCTRL": "Ctrl",
    "KEY_LEFTALT": "Alt", "KEY_RIGHTALT": "AltGr", "KEY_CAPSLOCK": "AltGr",
    "KEY_LEFTSHIFT": "Shift", "KEY_RIGHTSHIFT": "Shift",
}
ORDEM = ["Super", "Ctrl", "Alt", "AltGr", "Shift"]
NOMES = {
    "SPACE": "Espaço", "ENTER": "Enter", "KPENTER": "Enter", "ESC": "Esc", "TAB": "Tab",
    "BACKSPACE": "⌫", "DELETE": "Del", "UP": "↑", "DOWN": "↓", "LEFT": "←", "RIGHT": "→",
    "HOME": "Home", "END": "End", "PAGEUP": "PgUp", "PAGEDOWN": "PgDn", "SYSRQ": "Print",
    "MINUS": "-", "EQUAL": "=", "LEFTBRACE": "[", "RIGHTBRACE": "]", "SEMICOLON": ";",
    "APOSTROPHE": "'", "GRAVE": "`", "BACKSLASH": "\\", "COMMA": ",", "DOT": ".", "SLASH": "/",
    "VOLUMEUP": "Vol +", "VOLUMEDOWN": "Vol −", "MUTE": "Mudo", "PLAYPAUSE": "Play",
    "BRIGHTNESSUP": "Brilho +", "BRIGHTNESSDOWN": "Brilho −",
}
CSS = """
/* Quase transparente, não vazio: sem conteúdo nenhum o GTK não envia o quadro
   novo e a última tecla ficaria presa na tela. */
window { background: rgba(0,0,0,0.01); }
label { font-family: "JetBrainsMono Nerd Font"; font-size: 30px; font-weight: bold;
  color: #cba6f7; background: rgba(30,30,46,0.94); border: 2px solid #cba6f7;
  border-radius: 14px; padding: 6px 22px; }
label.dica { font-size: 15px; color: #a6adc8; border-color: #45475a; }
"""


def nome(tecla):
    t = tecla.removeprefix("KEY_")
    return NOMES.get(t, t if len(t) <= 3 else t.capitalize())


class App(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="com.gregio.teclas", flags=Gio.ApplicationFlags.NON_UNIQUE)
        self.presos, self.timer, self.proc, self.oculto = {}, 0, None, False

    def do_activate(self):
        css = Gtk.CssProvider()
        css.load_from_string(CSS)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, 900)
        self.rotulo = Gtk.Label(halign=Gtk.Align.CENTER, valign=Gtk.Align.CENTER)
        alca = Gtk.WindowHandle(child=self.rotulo)  # arrastar move a janela
        janela = Gtk.ApplicationWindow(application=self, title="Teclas", decorated=False, child=alca)
        janela.set_default_size(440, 70)
        janela.present()
        for s in (signal.SIGTERM, signal.SIGINT):
            GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, s, self.fechar)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, self.alterna)
        self.marca()
        self.proc = subprocess.Popen(["pkexec", CLI], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        os.set_blocking(self.proc.stdout.fileno(), False)
        self.resto = b""
        GLib.io_add_watch(self.proc.stdout.fileno(), GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.chegou)
        self.repouso()

    def repouso(self):
        """Sem tecla apertada: cápsula discreta, para dar onde agarrar."""
        self.rotulo.set_css_classes(["dica"])
        self.rotulo.set_text("\uf11c  arraste")
        self.rotulo.set_opacity(0.75)

    def mostra(self, texto):
        self.rotulo.set_css_classes([])
        self.rotulo.set_text(texto)
        self.rotulo.set_opacity(1)
        if self.timer:
            GLib.source_remove(self.timer)
        self.timer = GLib.timeout_add(SOME_EM_MS, self.some)

    def marca(self):
        """Arquivo que a barra lê para saber se o quadrinho está oculto."""
        if self.oculto:
            open(MARCA, "w").close()
        elif os.path.exists(MARCA):
            os.remove(MARCA)

    def alterna(self):
        self.oculto = not self.oculto
        self.marca()
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = 0
        if self.oculto:
            self.rotulo.set_opacity(0)
        else:
            self.repouso()
        return True

    def some(self):
        self.timer = 0
        if not self.oculto:
            self.repouso()
        return False

    def chegou(self, fd, _cond):
        try:
            dados = os.read(fd, 65536)
        except BlockingIOError:
            return True
        if not dados:  # senha cancelada ou leitor encerrado
            self.fechar()
            return False
        *linhas, self.resto = (self.resto + dados).split(b"\n")
        for linha in linhas:
            try:
                self.evento(json.loads(linha))
            except (ValueError, KeyError):
                pass
        return True

    def evento(self, e):
        if e["event_name"] != "KEYBOARD_KEY":
            return
        tecla, apertou = e["key_name"], e["state_name"] == "PRESSED"
        if tecla in MODS:
            if apertou:
                self.presos[tecla] = MODS[tecla]
            else:
                self.presos.pop(tecla, None)
        elif apertou and not self.oculto:
            mods = [m for m in ORDEM if m in self.presos.values()]
            self.mostra(" + ".join([*mods, nome(tecla)]))

    def fechar(self):
        self.oculto = False
        self.marca()
        if self.proc and self.proc.poll() is None:
            try:
                self.proc.stdin.write(b"stop\n")  # o leitor roda como root: não dá para matá-lo
                self.proc.stdin.close()
            except OSError:
                pass
        self.quit()
        return False


sys.exit(App().run([]))
