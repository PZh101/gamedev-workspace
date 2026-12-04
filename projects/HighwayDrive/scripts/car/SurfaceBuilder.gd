class_name SurfaceBuilder
extends RefCounted
## 自算法线的三角网格构造器：顶点按位置+分组焊接，同组内共享法线 →
## 曲面平滑、折角处保持硬边；法线按参考点统一朝向（内表面朝车内 / 外表面朝外）。
##
## 独立成组件后，车身各部件（外壳/温室/内饰/玻璃）都能共用同一套网格工具，
## 不必各自复制一份实现。

var _verts: Array[Vector3] = []
var _tris: Array = []
var _weld: Dictionary = {}

func _vertex(p: Vector3, g: int) -> int:
	var key := "%d|%.4f|%.4f|%.4f" % [g, p.x, p.y, p.z]
	if _weld.has(key):
		return _weld[key]
	var idx := _verts.size()
	_verts.append(p)
	_weld[key] = idx
	return idx

func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, g: int) -> void:
	var ia := _vertex(a, g)
	var ib := _vertex(b, g)
	var ic := _vertex(c, g)
	_tris.append([ia, ib, ic])
	_tris.append([ia, ic, _vertex(d, g)])

func add_tri(a: Vector3, b: Vector3, c: Vector3, g: int) -> void:
	_tris.append([_vertex(a, g), _vertex(b, g), _vertex(c, g)])

## 以多边形中心为扇心封闭一个轮廓（用于车头 / 车尾端面封口）
func add_fan(loop: Array, g: int, clockwise: bool) -> void:
	if loop.size() < 3:
		return
	var center := Vector3.ZERO
	for pt: Vector3 in loop:
		center += pt
	center /= float(loop.size())
	for i in range(loop.size()):
		var a: Vector3 = loop[i]
		var c: Vector3 = loop[(i + 1) % loop.size()]
		if clockwise:
			add_tri(center, c, a, g)
		else:
			add_tri(center, a, c, g)

## 生成网格。ref 为"可见侧"基准点：inward=true 表示表面朝向 ref（车内内饰件），
## false 表示背向 ref（车身外蒙皮）。
func to_mesh(ref: Vector3, inward: bool) -> ArrayMesh:
	var normals: Array[Vector3] = []
	normals.resize(_verts.size())
	for i in range(_verts.size()):
		normals[i] = Vector3.ZERO
	for t: Array in _tris:
		var ia: int = t[0]
		var ib: int = t[1]
		var ic: int = t[2]
		var n := (_verts[ib] - _verts[ia]).cross(_verts[ic] - _verts[ia])
		normals[ia] = normals[ia] + n
		normals[ib] = normals[ib] + n
		normals[ic] = normals[ic] + n
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: Array in _tris:
		for idx: int in t:
			var nrm := normals[idx].normalized()
			var to_ref := (ref - _verts[idx]).normalized()
			var facing := nrm.dot(to_ref)
			if (inward and facing < 0.0) or (not inward and facing > 0.0):
				nrm = -nrm
			st.set_normal(nrm)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(_verts[idx])
	return st.commit()

## 由若干行顶点（每行点数一致）铺成四边形网格
static func grid(b: SurfaceBuilder, rows: Array, g: int) -> void:
	for r in range(rows.size() - 1):
		var a: Array = rows[r]
		var c: Array = rows[r + 1]
		for i in range(a.size() - 1):
			b.add_quad(a[i], a[i + 1], c[i + 1], c[i], g)
