// Пересборка World/world.tscn под клетку 16: наборы тайлов из World/Tiles, слои Grass, Decor, Water,
// тестовая карта из test_map_layers.txt. Старые плитки (PNG и .tres) остаются в проекте, сцена их не использует
const fs = require("fs");
const scratch = __dirname + "/";
const path = "D:/Godot/Projects/ByteBound Refactor/World/world.tscn";
const layers = {};
for (const line of fs.readFileSync(scratch + "test_map_layers.txt", "utf8").split(/\r?\n/)) {
	const at = line.indexOf("=");
	if (at > 0) layers[line.slice(0, at)] = line.slice(at + 1);
}
const old = fs.readFileSync(path, "utf8");
const nodes = old.slice(old.indexOf('[node name="World"'));
const data = (name) => layers[name] ? `tile_map_data = PackedByteArray("${layers[name]}")\n` : "";
let body = nodes;
const replaceBlock = (start, end, text) => {
	const a = body.indexOf(start);
	const b = body.indexOf(end, a);
	if (a < 0 || b < 0) { console.log("MISSING block " + start); process.exit(1); }
	body = body.slice(0, a) + text + body.slice(b);
};
replaceBlock('[node name="Terrain"', '[node name="Cables"',
`[node name="Terrain" type="TileMapLayer" parent="." unique_id=510032782]
use_parent_material = true
${data("Ground")}tile_set = ExtResource("2_terrain")

[node name="Grass" type="TileMapLayer" parent="."]
use_parent_material = true
${data("Grass")}tile_set = ExtResource("2_terrain")

[node name="Decor" type="TileMapLayer" parent="."]
use_parent_material = true
${data("Decor")}tile_set = ExtResource("2_terrain")

[node name="Water" type="TileMapLayer" parent="."]
use_parent_material = true
${data("Water")}tile_set = ExtResource("2_terrain")

`);
replaceBlock('[node name="GatherableLayer"', '[node name="Buildings"',
`[node name="GatherableLayer" type="TileMapLayer" parent="." unique_id=870745358]
y_sort_enabled = true
use_parent_material = true
${data("Objects")}tile_set = ExtResource("3_objects")

`);
const header = `[gd_scene format=4 uid="uid://cwv2tgwhevfji"]

[ext_resource type="Script" uid="uid://bc6hm5pl2jaaa" path="res://World/world.gd" id="1_j8job"]
[ext_resource type="TileSet" path="res://World/Tiles/terrain.tres" id="2_terrain"]
[ext_resource type="TileSet" path="res://World/Tiles/objects.tres" id="3_objects"]
[ext_resource type="Script" path="res://World/buildings.gd" id="3_bldgs"]

`;
fs.writeFileSync(path, header + body);
console.log("ok, bytes", (header + body).length);
