# Vuelca el texto de un Word (párrafos y tablas en orden, sin repetir celdas combinadas) y extrae sus imágenes.
#   python -I leer_docx.py <archivo.docx> <carpeta_vacía_para_imágenes>
# Imprime el texto y la lista de imágenes extraídas (las .wmf/.emf no se pueden ver: cuéntalas como evidencia gráfica).
import os, sys, zipfile
import docx
from docx.table import Table
from docx.text.paragraph import Paragraph

def bloques(d):
    for el in d.element.body.iterchildren():
        if el.tag.endswith('}p'):
            t = Paragraph(el, d).text.strip()
            if t: yield t
        elif el.tag.endswith('}tbl'):
            for fila in Table(el, d).rows:
                celdas = list(dict.fromkeys(c.text.strip() for c in fila.cells))
                if any(celdas): yield ' | '.join(c for c in celdas if c)

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
if len(sys.argv) != 3: sys.exit(__doc__)
ruta, destino = sys.argv[1:]
print('\n'.join(bloques(docx.Document(ruta))))
os.makedirs(destino, exist_ok=True)
with zipfile.ZipFile(ruta) as z:
    medios = [n for n in z.namelist() if n.startswith('word/media/')]
    print(f'\n[{len(medios)} imágenes]')
    for n in medios:
        out = os.path.join(destino, os.path.basename(n))
        open(out, 'wb').write(z.read(n))
        print(out)
