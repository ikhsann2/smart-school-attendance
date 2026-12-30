"""Isi kamera virtual 640x480 ke stdout: orang yang menoleh dan tersenyum, atau QR terbaru saat berkas <qr>.tampil ada.
Emulator memberi gambar yang sama ke kamera depan dan belakang, jadi isinya yang diganti."""
import os, subprocess, sys
import qrcode
from PIL import Image
video, qr = sys.argv[1:]
src = subprocess.Popen(['ffmpeg', '-v', 'error', '-re', '-stream_loop', '-1', '-i', video, '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], stdout=subprocess.PIPE)
last = code = None
while frame := src.stdout.read(640 * 480 * 3):
    if os.path.exists(qr + '.tampil') and os.path.exists(qr):
        text = open(qr).read()
        if text != last:
            q = qrcode.QRCode(border=4, box_size=10); q.add_data(text); q.make(fit=True)
            c = Image.new('RGB', (640, 480), 'white'); c.paste(q.make_image().convert('RGB').resize((280, 280), Image.NEAREST), (20, 100))
            last, code = text, c.tobytes()
        frame = code
    sys.stdout.buffer.write(frame); sys.stdout.buffer.flush()
