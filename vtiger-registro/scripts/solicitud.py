# Crea el Word de la solicitud en la copia local del SVN, en la ruta que trae el correo.
#   python solicitud.py <datos.json>
# datos.json: { "svn": "svn://...", "fecha" (AAAA-MM-DD),"distribuidor", "contactoDistribuidor", "elaboro", "cliente", "contactoCliente",
#               "correo", "referencia", "modulos", "poliza", "version", "descripcion", "justificacion", "observaciones" }
# Sin "svn" usa "destino" (ruta local completa); "plantilla" cambia la plantilla. No sobrescribe un archivo existente.
import json, os, re, sys
import docx
from docx.oxml.ns import qn
from docx.text.paragraph import Paragraph

AQUI = os.path.dirname(os.path.abspath(__file__))
PLANTILLA = os.path.join(AQUI, '..', 'plantillas', 'SolicitudDeCambio.docx')
SVN = 'svn://192.168.0.10/03 CAMBIOS Y CORRECCIONES/'
LOCAL = 'C:\\'

# (fila, celda) de cada dato en la tabla de la solicitud
CELDAS = {
    'distribuidor': (0, 1), 'fecha': (0, 4), 'contactoDistribuidor': (1, 1), 'elaboro': (1, 4),
    'cliente': (2, 1), 'contactoCliente': (2, 4), 'correo': (3, 4), 'referencia': (4, 1),
    'modulos': (5, -1), 'poliza': (6, -1), 'version': (7, 1),
    'descripcion': (9, 0), 'justificacion': (11, 0), 'observaciones': (13, 0),
}


def ruta_local(svn):
    if not svn.startswith(SVN):
        sys.exit(f'La ruta no empieza con {SVN}: {svn}')
    r = LOCAL + svn[len(SVN):].replace('/', '\\').strip()
    return r if r.lower().endswith('.docx') else r + '.docx'


def poner(celda, texto):
    # Conserva el formato de la primera corrida; \n se vuelve salto de línea
    if celda.tables:  # Cliente va en una tabla anidada
        celda = celda.tables[0].rows[0].cells[-1]
    sdt = celda._tc.find(qn('w:sdt'))
    if sdt is not None:  # Fecha: control de contenido tipo fecha (dd/MM/yyyy)
        fecha = sdt.find('.//' + qn('w:date'))
        for marca in sdt.findall('.//' + qn('w:showingPlcHdr')):
            marca.getparent().remove(marca)
        if fecha is not None and texto:
            a, m, dd = texto.split('-')
            fecha.set(qn('w:fullDate'), f'{texto}T00:00:00Z')
            texto = f'{dd}/{m}/{a}'
        parrafos = [Paragraph(x, celda) for x in sdt.find(qn('w:sdtContent')).findall(qn('w:p'))]
    else:
        parrafos = celda.paragraphs
    p = parrafos[0]
    for extra in parrafos[1:]:
        extra._p.getparent().remove(extra._p)
    # Formato de la primera corrida (aunque esté dentro de una liga o campo); se quita todo lo demás del párrafo
    r0 = p._p.find('.//' + qn('w:r'))
    rpr = r0.find(qn('w:rPr')) if r0 is not None else None
    for hijo in list(p._p):
        if hijo.tag != qn('w:pPr'):
            p._p.remove(hijo)
    run = p.add_run(texto)
    if rpr is not None:
        for x in rpr.findall(qn('w:rStyle')):
            rpr.remove(x)
        run._r.insert(0, rpr)


def main():
    datos = json.load(open(sys.argv[1], encoding='utf-8'))
    destino = ruta_local(datos['svn']) if datos.get('svn') else datos['destino']
    if os.path.exists(destino):
        print(json.dumps({'creado': False, 'archivo': destino, 'motivo': 'ya existe'}, ensure_ascii=False))
        return
    if not os.path.isdir(os.path.dirname(destino)):
        sys.exit(f'No existe la carpeta local {os.path.dirname(destino)}')
    d = docx.Document(datos.get('plantilla') or PLANTILLA)
    t = d.tables[0]
    for k, (f, c) in CELDAS.items():
        poner(t.rows[f].cells[c], str(datos.get(k) or ''))
    d.core_properties.author = d.core_properties.last_modified_by = datos.get('autor', 'Jorge Galvez')
    d.save(destino)
    print(json.dumps({'creado': True, 'archivo': destino}, ensure_ascii=False))


if __name__ == '__main__':
    main()
