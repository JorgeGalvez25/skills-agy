# Vuelca el texto de un Word (párrafos, tablas y controles de contenido en orden) y extrae sus imágenes.
#   python -I leer_docx.py <archivo.docx> <carpeta_vacía_para_imágenes>
# Imprime el texto y la lista de imágenes extraídas (las .wmf/.emf no se pueden ver: cuéntalas como evidencia gráfica).
import os, sys, zipfile
import xml.etree.ElementTree as ET

W = '{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
OMITIR = {f'{W}del', f'{W}delText', f'{W}instrText', f'{W}pPr', f'{W}rPr', f'{W}sdtPr', f'{W}tblPr', f'{W}tblGrid', f'{W}trPr', f'{W}tcPr'}

def es_placeholder(sdt):
    pr = sdt.find(f'{W}sdtPr')
    return pr is not None and pr.find(f'{W}showingPlcHdr') is not None

def texto_p(p):
    partes = []
    def caminar(el):
        for h in el:
            t = h.tag
            if t in OMITIR: continue
            if t == f'{W}sdt':
                if not es_placeholder(h):
                    c = h.find(f'{W}sdtContent')
                    if c is not None: caminar(c)
            elif t == f'{W}t' and h.text:
                partes.append(h.text)
            elif t == f'{W}tab':
                partes.append('\t')
            elif t in (f'{W}br', f'{W}cr'):
                partes.append('\n')
            else:
                caminar(h)
    caminar(p)
    return ''.join(partes).strip()

def texto_celda(tc):
    lineas = []
    def caminar(el):
        for h in el:
            t = h.tag
            if t in OMITIR: continue
            if t == f'{W}p':
                s = texto_p(h)
                if s: lineas.append(s)
            elif t == f'{W}sdt':
                if not es_placeholder(h):
                    c = h.find(f'{W}sdtContent')
                    if c is not None: caminar(c)
            elif t == f'{W}tbl':
                lineas.extend(bloques_tabla(h))
            else:
                caminar(h)
    caminar(tc)
    return '\n'.join(lineas)

def hijos(el, tag):
    for h in el:
        if h.tag == tag:
            yield h
        elif h.tag == f'{W}sdt' and not es_placeholder(h):
            c = h.find(f'{W}sdtContent')
            if c is not None: yield from hijos(c, tag)

def bloques_tabla(tbl):
    for tr in hijos(tbl, f'{W}tr'):
        celdas = [texto_celda(tc) for tc in hijos(tr, f'{W}tc')]
        if any(celdas): yield ' | '.join(c for c in celdas if c)

def bloques(contenedor):
    for el in contenedor:
        t = el.tag
        if t == f'{W}p':
            s = texto_p(el)
            if s: yield s
        elif t == f'{W}tbl':
            yield from bloques_tabla(el)
        elif t == f'{W}sdt' and not es_placeholder(el):
            c = el.find(f'{W}sdtContent')
            if c is not None: yield from bloques(c)

sys.stdout.reconfigure(encoding='utf-8', errors='replace')
if len(sys.argv) != 3: sys.exit(__doc__)
ruta, destino = sys.argv[1:]
os.makedirs(destino, exist_ok=True)
with zipfile.ZipFile(ruta) as z:
    body = ET.fromstring(z.read('word/document.xml')).find(f'{W}body')
    if body is not None:
        print('\n'.join(bloques(body)))
    medios = [n for n in z.namelist() if n.startswith('word/media/')]
    print(f'\n[{len(medios)} imágenes]')
    for n in medios:
        out = os.path.join(destino, os.path.basename(n))
        open(out, 'wb').write(z.read(n))
        print(out)
