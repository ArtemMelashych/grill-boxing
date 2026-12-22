# Кепка-сеточка (тракер, 90-е) с раскройкой cap_atlas.jpg. Blender 4.x / 5.x, только bpy, bmesh, math.
# Запуск: Scripting → Open → Run Script (картинка cap_atlas.jpg рядом со скриптом), или
#   blender -b --python trucker_cap.py
# Всё кладётся в коллекцию "Trucker_Cap": голова ~0.19 м в ширину, низ кепки на Z=0,
# козырёк смотрит в −Y.
#
# Как устроена раскройка (2048×2048, координаты ниже в пикселях, y сверху вниз):
#   • перед с орлом «USA CALIFORNIA» — две передние панели с общим швом посередине;
#     верх купола сходится в точку у пуговицы;
#   • две сетчатые детали — веер из четырёх клиньев (тесьма на швах), раствор ~146°, вершина
#     у пуговицы: каждая деталь закрывает бок и половину затылка;
#   • две изогнутые гладкие детали — подкладка передней панели изнутри (левая и правая половины);
#   • пуговица, козырёк (полумесяц: вогнутый край пришит к куполу) и ремешок с кнопками.
# Каждая 3D-деталь параметризована так же, как её выкройка (s — поперёк, t — от макушки к краю),
# поэтому рисунок ложится без перекосов, а ячейки сетки расходятся веером, как на крое.
import math
import os

import bmesh
import bpy
from mathutils import Vector

COLL = "Trucker_Cap"
IMG_NAME = "cap_atlas.jpg"
SIZE = 2048.0

# ---------------------------------------------------------------- размеры, метры
RX, RY = .093, .103            # полуоси края: вбок, вперёд-назад (окружность ~62 см)
H_FRONT, H_BACK = .118, .097   # высота купола: высокий перед тракера, ниже к затылку
FRONT_HALF = 60.0              # передняя панель: ±60° вокруг носа
OPEN_HALF = 21.0               # вырез над ремешком: полуширина, градусы
OPEN_DEPTH = .3                # и высота (доля от края до макушки)
VISOR_SPAN = 74.0              # козырёк пришит от −74° до +74°
BRIM = .072                    # вылет козырька посередине
BRIM_ARCH = .028               # насколько края козырька ниже середины (изгиб «домиком»)
DETAIL = 1.0                   # густота сетки: 1 — для рендера, ~.5 — для игры
RINGS = 26                     # колец по высоте купола (умножается на DETAIL)


def dn(n, low=4):
    return max(low, int(round(n * DETAIL)))


def px(x, y):
    """Пиксель картинки (y сверху) → UV Blender (v снизу)."""
    return (x / SIZE, 1.0 - y / SIZE)


def lerp(a, b, t):
    return a + (b - a) * t


def bez(a, m, b, t):
    """Квадратичная кривая через a, m (середина) и b."""
    c = (2 * m[0] - (a[0] + b[0]) / 2, 2 * m[1] - (a[1] + b[1]) / 2)
    u = 1 - t
    return (u * u * a[0] + 2 * u * t * c[0] + t * t * b[0], u * u * a[1] + 2 * u * t * c[1] + t * t * b[1])


# ---------------------------------------------------------------- выкройки: (s, t) → пиксель
def uv_front(s, t):
    # Купол с орлом: вершина (1024, 150), низ боков y≈1002, середина низа провисает до 1072.
    u = 2 * s - 1
    top, bottom = 150.0, 1002.0
    y0 = lerp(top, bottom, t)
    hw = 522 * math.sqrt(max(0.0, 1 - ((bottom - y0) / (bottom - top)) ** 2))
    return px(1024 + u * hw, y0 + 70 * (1 - u * u) * t ** 3)


MESH_APEX = (492.0, 1450.0)    # вершина веера левой сетчатой детали
MESH_HALF = 72.5               # половина раствора веера по краю детали
MESH_R = 458.0                 # от вершины до нижнего края


def uv_mesh(s, t, right):
    # s = 0 — край, обращённый к переду (верхний край веера), s = 1 — середина затылка (нижний).
    r = t * MESH_R
    # Держимся в 16 px от обводки детали: у вершины веера, где край близко, раствор сужается.
    half = max(0.0, MESH_HALF - math.degrees(math.asin(min(1.0, 16.0 / max(r, 1e-3)))))
    a = math.radians(lerp(-half, half, s))
    x = MESH_APEX[0] - r * math.cos(a)        # левая деталь раскрывается влево
    y = MESH_APEX[1] + r * math.sin(a)
    return px(SIZE - x if right else x, y)


# Подкладка (левая гладкая деталь): левый край вогнут, правый выгнут, верх скошен.
LINING_LEFT = ((44, 222), (92, 552), (50, 822))
LINING_RIGHT = ((382, 62), (488, 452), (392, 918))


def uv_lining(s, t, right):
    # s поперёк детали (0 — её левый край), t сверху вниз. Правая деталь — зеркало левой.
    a = bez(*LINING_LEFT, t)
    b = bez(*LINING_RIGHT, t)
    x, y = lerp(a[0], b[0], s), lerp(a[1], b[1], s)
    return px(SIZE - x if right else x, y)


def uv_visor(u, v):
    # Козырёк-полумесяц: вогнутый внутренний край (пришит к куполу), снаружи — «U».
    b = u * math.pi / 2
    ix, iy = 1024 + 506 * u, 1058 + 242 * (1 - u * u)
    ox, oy = 1024 + 506 * math.sin(b), 1058 + 718 * math.cos(b)
    return px(lerp(ix, ox, v), lerp(iy, oy, v))


def uv_plain(s, t):
    # Гладкая ткань без строчек (правый тканевый конец ремешка) — для тесьмы и налобной ленты.
    return px(lerp(1500, 1568, s % 1.0), lerp(1884, 1972, t))


# ---------------------------------------------------------------- форма купола
def crown_point(az_deg, t):
    """az 0° — нос (−Y), растёт к +X; t 0 — макушка, 1 — край."""
    az = math.radians(az_deg)
    front = max(0.0, math.cos(az))
    # У макушки высота одна на всех азимутах (иначе у пуговицы обрыв), к краю — своя.
    h_top = lerp(H_BACK, H_FRONT, .62)
    h = lerp(h_top, lerp(H_BACK, H_FRONT, .5 + .5 * math.cos(az)), min(1.0, t * 1.8))
    # Суперэллипс в вертикальном разрезе: спереди «коробка» тракера (высокий почти отвесный
    # перед, плоский верх), к затылку — круглый купол.
    p = lerp(2.3, 3.5, front ** 1.5)
    th = t * math.pi / 2
    rs = math.sin(th) ** (2 / p)
    z = h * math.cos(th) ** (2 / p)
    back = .012 * (1 - t) ** 2                 # макушка чуть сдвинута назад
    return Vector((RX * math.sin(az) * rs, -RY * math.cos(az) * rs + back, z))


def opening_end(az_deg):
    """До какого t доходит купол на этом азимуте: сзади — полукруглый вырез над ремешком."""
    d = abs((az_deg % 360) - 180)
    if d >= OPEN_HALF:
        return 1.0
    return 1.0 - OPEN_DEPTH * (1 - (d / OPEN_HALF) ** 2) ** .5


# Панели по кругу.
PANELS = [
    (-FRONT_HALF, FRONT_HALF, 28, lambda s, t: uv_front(s, t)),
    (FRONT_HALF, 180, 36, lambda s, t: uv_mesh(s, t, True)),
    (180, 360 - FRONT_HALF, 36, lambda s, t: uv_mesh(1 - s, t, False)),
]


# ---------------------------------------------------------------- коллекция, картинка, материал
def reset_collection():
    old = bpy.data.collections.get(COLL)
    if old:
        for ob in list(old.all_objects):
            data = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            if data is not None and data.users == 0 and isinstance(data, bpy.types.Mesh):
                bpy.data.meshes.remove(data)
        bpy.data.collections.remove(old)
    coll = bpy.data.collections.new(COLL)
    bpy.context.scene.collection.children.link(coll)
    return coll


def find_image():
    candidates = []
    try:
        candidates.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), IMG_NAME))
    except NameError:
        pass
    if bpy.data.filepath:
        candidates.append(os.path.join(os.path.dirname(bpy.data.filepath), IMG_NAME))
    for text in bpy.data.texts:                      # скрипт открыт во вкладке Scripting
        if text.filepath:
            candidates.append(os.path.join(os.path.dirname(bpy.path.abspath(text.filepath)), IMG_NAME))
    for path in candidates:
        if os.path.exists(path):
            return bpy.data.images.load(path, check_existing=True)
    raise FileNotFoundError("Положи %s рядом со скриптом" % IMG_NAME)


def cap_material(img):
    mat = bpy.data.materials.get("Trucker_Cap") or bpy.data.materials.new("Trucker_Cap")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (200, 0)
    bsdf.inputs["Roughness"].default_value = .8
    if "Sheen Weight" in bsdf.inputs:
        bsdf.inputs["Sheen Weight"].default_value = .3
        bsdf.inputs["Sheen Roughness"].default_value = .4
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.location = (-300, 0)
    tex.image = img
    tex.interpolation = "Cubic"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    # Рельеф из самой картинки: строчки, тесьма, ячейки сетки, рубчик ткани.
    bump = nt.nodes.new("ShaderNodeBump")
    bump.location = (0, -250)
    bump.inputs["Distance"].default_value = .0012
    bump.inputs["Strength"].default_value = .7
    nt.links.new(tex.outputs["Color"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return mat


def finish(name, bm, coll, mat, thickness=0.0, subsurf=1, outward=None):
    """bmesh → объект. outward: точка, от которой нормали должны смотреть наружу (или None)."""
    bm.normal_update()
    if outward is not None:
        score = sum(f.normal.dot(f.calc_center_median() - outward) for f in bm.faces)
        if score < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    me.materials.append(mat)
    if thickness:
        sol = ob.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = thickness
        sol.offset = -1.0
        sol.use_even_offset = True
        sol.use_quality_normals = True
    if subsurf:
        sub = ob.modifiers.new("Subdivision", "SUBSURF")
        sub.levels = subsurf
        sub.render_levels = subsurf
        sub.uv_smooth = "PRESERVE_BOUNDARIES"
    return ob


def grid_faces(bm, uv, rows, uvs):
    """Квадратная сетка вершин rows[i][j] с UV uvs[i][j] → грани."""
    for i in range(len(rows) - 1):
        for j in range(len(rows[i]) - 1):
            f = bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
            for loop, (a, b) in zip(f.loops, ((i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j))):
                loop[uv].uv = uvs[a][b]


# ---------------------------------------------------------------- купол
def crown_columns():
    cols = []
    for k, (a0, a1, n, mapper) in enumerate(PANELS):
        n = dn(n)
        for i in range(n + 1):
            cols.append((lerp(a0, a1, i / n), k, i / n))
    return cols


def make_crown(coll, mat):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    apex = bm.verts.new(crown_point(0, 0))
    # Вершины общие у соседних панелей (шов без щели), UV у каждой панели свои.
    shared = {}
    rings = dn(RINGS)
    for k, (a0, a1, n, mapper) in enumerate(PANELS):
        n = dn(n)
        rows, uvs = [], []
        for r in range(1, rings + 1):
            row, urow = [], []
            for i in range(n + 1):
                s = i / n
                az = lerp(a0, a1, s)
                # Вырез сжимает только низ панели; у макушки кольца не трогаем, иначе там залом.
                x = r / rings
                t = x * lerp(1.0, opening_end(az), x * x)
                key = (round(az % 360, 6), r)
                if key not in shared:
                    shared[key] = bm.verts.new(crown_point(az, t))
                row.append(shared[key])
                urow.append(mapper(s, t))
            rows.append(row)
            uvs.append(urow)
        grid_faces(bm, uv, rows, uvs)
        # Макушка: треугольники к пуговице.
        for i in range(n):
            f = bm.faces.new((apex, rows[0][i + 1], rows[0][i]))
            for loop, val in zip(f.loops, (mapper((i + .5) / n, 0.0), uvs[0][i + 1], uvs[0][i])):
                loop[uv].uv = val
    return finish("Cap_Crown", bm, coll, mat, .0026, 1, outward=Vector((0, 0, .04)))


# ---------------------------------------------------------------- подкладка передней панели
def make_lining(coll, mat):
    # Две половины изнутри передней панели, на 3 мм внутри купола; видны снизу.
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    n, m = dn(14), dn(18)
    for right in (False, True):
        a0, a1 = (-FRONT_HALF, 0.0) if not right else (0.0, FRONT_HALF)
        rows, uvs = [], []
        for r in range(m + 1):
            t = .12 + .88 * r / m
            row, urow = [], []
            for i in range(n + 1):
                s = i / n
                az = lerp(a0, a1, s)
                p = crown_point(az, t)
                p.xy *= .955
                p.z = max(.0, p.z - .004)
                row.append(bm.verts.new(p))
                # Левая половина: внешний (выгнутый) край детали — к середине лба.
                urow.append(uv_lining(s if not right else 1 - s, t, right))
            rows.append(row)
            uvs.append(urow)
        grid_faces(bm, uv, rows, uvs)
    return finish("Cap_Lining", bm, coll, mat, 0, 1, outward=Vector((0, -1.0, .05)))   # лицом внутрь


# ---------------------------------------------------------------- налобная лента и тесьма
def make_sweatband(coll, mat):
    # Лента изнутри по краю (кроме выреза), 3 см высотой.
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    n = dn(96)
    a0, a1 = 180 + OPEN_HALF + 2, 540 - OPEN_HALF - 2
    rows, uvs = [], []
    for z, tt in ((.001, 0.0), (.03, 1.0)):
        row, urow = [], []
        for i in range(n + 1):
            az = lerp(a0, a1, i / n)
            p = crown_point(az, 1.0)
            p.xy *= .968
            p.z = z
            row.append(bm.verts.new(p))
            urow.append(uv_plain(i / 6, tt))
        rows.append(row)
        uvs.append(urow)
    grid_faces(bm, uv, rows, uvs)
    return finish("Cap_Sweatband", bm, coll, mat, .0015, 0, outward=Vector((0, 0, .015)))


def tube(bm, uv, path, radius, seg=10):
    rings = []
    for k, p in enumerate(path):
        tan = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
        side = tan.cross(Vector((0, 0, 1)))
        if side.length < 1e-4:
            side = tan.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(tan).normalized()
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * i / seg) + up * math.sin(2 * math.pi * i / seg)) * radius) for i in range(seg)])
    for k in range(len(rings) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            f = bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
            for loop, (a, b) in zip(f.loops, ((i, k), (i + 1, k), (i + 1, k + 1), (i, k + 1))):
                loop[uv].uv = uv_plain(b / 4, a / seg)


def make_binding(coll, mat):
    # Тесьма по краю выреза над ремешком.
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    path = []
    nb = dn(40)
    for i in range(nb + 1):
        az = 180 - OPEN_HALF - 1.5 + (2 * OPEN_HALF + 3) * i / nb
        path.append(crown_point(az, min(1.0, opening_end(az))) * 1.0)
    tube(bm, uv, path, .0026, dn(10, 6))
    return finish("Cap_Binding", bm, coll, mat, 0, 1)


# ---------------------------------------------------------------- пуговица
def make_button(coll, mat):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=dn(24, 10), v_segments=dn(12, 6), radius=.0095)
    uv = bm.loops.layers.uv.new("UVMap")
    for v in bm.verts:
        v.co.z = max(v.co.z, -.0012) * .42
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv].uv = px(1428 + co.x / .0095 * 76, 166 - co.y / .0095 * 76)
    ob = finish("Cap_Button", bm, coll, mat, 0, 1)
    ob.location = crown_point(0, 0) - Vector((0, 0, .0015))
    return ob


# ---------------------------------------------------------------- козырёк
def make_visor(coll, mat):
    nu, nv = dn(48), dn(14)
    corner = crown_point(VISOR_SPAN, 1.0)
    width = corner.x + .004                  # у основания чуть шире купола
    reach = abs(corner.y) * 0 + (RY - abs(corner.y)) + BRIM
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, uvs = [], []
    for iv in range(nv + 1):
        v = iv / nv
        row, urow = [], []
        for iu in range(nu + 1):
            u = (2 * iu / nu - 1) * .985     # углы не сходятся в одну точку
            b = u * math.pi / 2
            inner = crown_point(u * VISOR_SPAN, 1.0)
            inner.xy *= .975                 # внутренний край заходит под купол
            sb, cb = math.sin(b), math.cos(b)
            # В плане — скруглённый прямоугольник (суперэллипс): прямые бока, широкий нос.
            ox = width * math.copysign(abs(sb) ** (2 / 3.0), sb)
            oy = corner.y - reach * abs(cb) ** (2 / 3.0)
            p = inner.lerp(Vector((ox, oy, 0)), v)
            # Изгиб «домиком» поперёк (края ниже середины), лёгкий наклон вперёд-вниз.
            d = min(1.0, (p.xy - inner.xy).length / reach * 1.1)
            p.z = .003 - (.009 * d + BRIM_ARCH * (p.x / width) ** 2 * d ** .8)
            row.append(bm.verts.new(p))
            urow.append(uv_visor(u, v))
        rows.append(row)
        uvs.append(urow)
    grid_faces(bm, uv, rows, uvs)
    bm.normal_update()
    if sum(f.normal.z for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    return finish("Cap_Visor", bm, coll, mat, .0038, 1)


# ---------------------------------------------------------------- ремешок
def make_strap(coll, mat):
    # Пластиковый ремешок поперёк выреза, по краю, чуть снаружи.
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    n = dn(30)
    rows, uvs = [], []
    for z, yy in ((.002, 1992), (.02, 1864)):
        row, urow = [], []
        for i in range(n + 1):
            s = i / n
            az = 180 - OPEN_HALF - 7 + (2 * OPEN_HALF + 14) * s
            p = crown_point(az, 1.0)
            # Поперёк выреза — снаружи, концы заправлены внутрь купола (пришиты изнутри).
            inside = min(1.0, max(0.0, (abs(az - 180) - OPEN_HALF + 1.5) / 3.0))
            p.xy *= lerp(1.012, .975, inside)
            p.z = z
            row.append(bm.verts.new(p))
            urow.append(px(lerp(460, 1590, s), yy))
        rows.append(row)
        uvs.append(urow)
    grid_faces(bm, uv, rows, uvs)
    return finish("Cap_Strap", bm, coll, mat, .0022, 0, outward=Vector((0, 0, .01)))


def build():
    coll = reset_collection()
    mat = cap_material(find_image())
    make_crown(coll, mat)
    make_lining(coll, mat)
    make_sweatband(coll, mat)
    make_binding(coll, mat)
    make_button(coll, mat)
    make_visor(coll, mat)
    make_strap(coll, mat)
    return coll


if __name__ == "__main__":
    build()
