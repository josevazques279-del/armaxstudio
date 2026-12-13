use std::collections::HashMap;
use std::io::Cursor;

use rbx_dom_weak::{InstanceBuilder, Ustr, WeakDom};
use rbx_types::{CFrame, Color3, Matrix3, Ref, Variant, Vector3};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Vec3Dto {
    pub x: f32,
    pub y: f32,
    pub z: f32,
}

impl Default for Vec3Dto {
    fn default() -> Self {
        Self { x: 0.0, y: 0.0, z: 0.0 }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RgbaDto {
    pub r: f64,
    pub g: f64,
    pub b: f64,
    #[serde(default = "default_alpha")]
    pub a: f64,
}

fn default_alpha() -> f64 {
    1.0
}

impl Default for RgbaDto {
    fn default() -> Self {
        Self { r: 0.64, g: 0.64, b: 0.65, a: 1.0 }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LightingDto {
    pub clock_time: f64,
    pub brightness: f64,
    pub fog_enabled: bool,
}

impl Default for LightingDto {
    fn default() -> Self {
        Self {
            clock_time: 14.0,
            brightness: 1.0,
            fog_enabled: false,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct NodeDto {
    pub id: String,
    pub name: String,
    pub kind: String,
    pub parent_id: Option<String>,
    pub shape: String,
    pub position: Vec3Dto,
    pub size: Vec3Dto,
    pub rotation: Vec3Dto,
    pub color: RgbaDto,
    pub material: String,
    pub transparency: f64,
    pub anchored: bool,
    pub can_collide: bool,
    pub cast_shadow: bool,
    pub light_intensity: f64,
    pub light_range: f64,
    pub script_source: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ProjectDto {
    pub id: String,
    pub name: String,
    pub lighting: LightingDto,
    pub nodes: Vec<NodeDto>,
}

fn new_node(name: &str, kind: &str, parent_id: Option<String>) -> NodeDto {
    NodeDto {
        id: Uuid::new_v4().to_string().to_uppercase(),
        name: name.to_string(),
        kind: kind.to_string(),
        parent_id,
        shape: "Block".to_string(),
        position: Vec3Dto::default(),
        size: Vec3Dto { x: 4.0, y: 1.0, z: 4.0 },
        rotation: Vec3Dto::default(),
        color: RgbaDto::default(),
        material: "Plastic".to_string(),
        transparency: 0.0,
        anchored: true,
        can_collide: true,
        cast_shadow: true,
        light_intensity: 1000.0,
        light_range: 24.0,
        script_source: String::new(),
    }
}

/// Converts a Roblox rotation Matrix3 to Euler XYZ degrees.
fn matrix_to_euler_deg(m: Matrix3) -> Vec3Dto {
    let sy = (-m.x.z).clamp(-1.0, 1.0);
    let y = sy.asin();
    let (x, z) = if sy.abs() < 0.9999 {
        (m.y.z.atan2(m.z.z), m.x.y.atan2(m.x.x))
    } else {
        ((-m.z.y).atan2(m.y.y), 0.0)
    };
    Vec3Dto {
        x: x.to_degrees(),
        y: y.to_degrees(),
        z: z.to_degrees(),
    }
}

fn euler_deg_to_matrix(rot: &Vec3Dto) -> Matrix3 {
    let (rx, ry, rz) = (
        rot.x.to_radians(),
        rot.y.to_radians(),
        rot.z.to_radians(),
    );
    let (sx, cx) = rx.sin_cos();
    let (sy, cy) = ry.sin_cos();
    let (sz, cz) = rz.sin_cos();

    Matrix3::new(
        Vector3::new(cy * cz, cy * sz, -sy),
        Vector3::new(sx * sy * cz - cx * sz, sx * sy * sz + cx * cz, sx * cy),
        Vector3::new(cx * sy * cz + sx * sz, cx * sy * sz - sx * cz, cx * cy),
    )
}

fn map_material_enum(val: u32) -> &'static str {
    match val {
        272 => "SmoothPlastic",
        1088 | 1040 => "Metal",
        288 => "Neon",
        512 | 528 => "Wood",
        1568 => "Glass",
        _ => "Plastic",
    }
}

/// Decodes either binary (.rbxl/.rbxm) or XML (.rbxlx/.rbxmx) into ProjectDto.
pub fn decode_roblox_bytes(bytes: &[u8], fallback_name: &str) -> Result<ProjectDto, String> {
    let is_binary = bytes.starts_with(b"<roblox!");
    let dom = if is_binary {
        rbx_binary::from_reader(Cursor::new(bytes))
            .map_err(|e| format!("Error decodificando binario .rbxl/.rbxm: {e}"))?
    } else {
        rbx_xml::from_reader_default(Cursor::new(bytes))
            .map_err(|e| format!("Error decodificando XML .rbxlx/.rbxmx: {e}"))?
    };

    let ws = new_node("Workspace", "Workspace", None);
    let lighting_node = new_node("Lighting", "Lighting", None);
    let sss = new_node("ServerScriptService", "ServerScriptService", None);

    let ws_id = ws.id.clone();
    let sss_id = sss.id.clone();
    let mut lighting = LightingDto::default();
    let mut nodes = vec![ws, lighting_node, sss];

    fn walk(
        dom: &WeakDom,
        referent: Ref,
        ws_id: &str,
        sss_id: &str,
        lighting: &mut LightingDto,
        out: &mut Vec<NodeDto>,
    ) {
        let Some(inst) = dom.get_by_ref(referent) else {
            return;
        };
        let cls = inst.class.as_str();

        if cls == "Lighting" {
            if let Some(Variant::Float32(ct)) = inst.properties.get(&Ustr::from("ClockTime")) {
                lighting.clock_time = *ct as f64;
            }
            if let Some(Variant::Float32(br)) = inst.properties.get(&Ustr::from("Brightness")) {
                lighting.brightness = *br as f64;
            }
        }

        match cls {
            "Part" | "WedgePart" | "CornerWedgePart" | "TrussPart" | "MeshPart" | "UnionOperation"
            | "SpawnLocation" | "Seat" | "VehicleSeat" => {
                let kind = if cls == "SpawnLocation" {
                    "SpawnLocation"
                } else {
                    "Part"
                };
                let mut n = new_node(&inst.name, kind, Some(ws_id.to_string()));
                if cls == "WedgePart" || cls == "CornerWedgePart" {
                    n.shape = "Wedge".to_string();
                } else if let Some(Variant::Enum(shape_enum)) =
                    inst.properties.get(&Ustr::from("shape"))
                {
                    n.shape = match shape_enum.to_u32() {
                        0 => "Sphere".to_string(),
                        2 => "Cylinder".to_string(),
                        _ => "Block".to_string(),
                    };
                }

                if let Some(Variant::CFrame(cf)) = inst.properties.get(&Ustr::from("CFrame")) {
                    n.position = Vec3Dto {
                        x: cf.position.x,
                        y: cf.position.y,
                        z: cf.position.z,
                    };
                    n.rotation = matrix_to_euler_deg(cf.orientation);
                }

                if let Some(Variant::Vector3(sz)) = inst
                    .properties
                    .get(&Ustr::from("size"))
                    .or_else(|| inst.properties.get(&Ustr::from("Size")))
                {
                    n.size = Vec3Dto {
                        x: sz.x.max(0.25),
                        y: sz.y.max(0.25),
                        z: sz.z.max(0.25),
                    };
                }

                if let Some(v) = inst
                    .properties
                    .get(&Ustr::from("Color3uint8"))
                    .or_else(|| inst.properties.get(&Ustr::from("Color")))
                {
                    match v {
                        Variant::Color3uint8(c) => {
                            n.color = RgbaDto {
                                r: c.r as f64 / 255.0,
                                g: c.g as f64 / 255.0,
                                b: c.b as f64 / 255.0,
                                a: 1.0,
                            };
                        }
                        Variant::Color3(c) => {
                            n.color = RgbaDto {
                                r: c.r as f64,
                                g: c.g as f64,
                                b: c.b as f64,
                                a: 1.0,
                            };
                        }
                        _ => {}
                    }
                }

                if let Some(Variant::Enum(mat)) = inst.properties.get(&Ustr::from("Material")) {
                    n.material = map_material_enum(mat.to_u32()).to_string();
                }
                if let Some(Variant::Float32(t)) = inst.properties.get(&Ustr::from("Transparency")) {
                    n.transparency = (*t as f64).clamp(0.0, 1.0);
                }
                if let Some(Variant::Bool(a)) = inst.properties.get(&Ustr::from("Anchored")) {
                    n.anchored = *a;
                }
                if let Some(Variant::Bool(c)) = inst.properties.get(&Ustr::from("CanCollide")) {
                    n.can_collide = *c;
                }
                if let Some(Variant::Bool(s)) = inst.properties.get(&Ustr::from("CastShadow")) {
                    n.cast_shadow = *s;
                }
                out.push(n);
            }
            "PointLight" => {
                let mut n = new_node(&inst.name, "PointLight", Some(ws_id.to_string()));
                if let Some(Variant::Float32(b)) = inst.properties.get(&Ustr::from("Brightness")) {
                    n.light_intensity = (*b as f64 * 1000.0).clamp(100.0, 4000.0);
                }
                if let Some(Variant::Float32(r)) = inst.properties.get(&Ustr::from("Range")) {
                    n.light_range = (*r as f64).clamp(4.0, 100.0);
                }
                if let Some(Variant::Color3(c)) = inst.properties.get(&Ustr::from("Color")) {
                    n.color = RgbaDto {
                        r: c.r as f64,
                        g: c.g as f64,
                        b: c.b as f64,
                        a: 1.0,
                    };
                }
                out.push(n);
            }
            "Script" | "LocalScript" | "ModuleScript" => {
                let mut n = new_node(&inst.name, "Script", Some(sss_id.to_string()));
                if let Some(Variant::String(src)) = inst.properties.get(&Ustr::from("Source")) {
                    n.script_source = src.clone();
                }
                out.push(n);
            }
            _ => {}
        }

        for &child in inst.children() {
            walk(dom, child, ws_id, sss_id, lighting, out);
        }
    }

    let root = dom.root_ref();
    for &child in dom.root().children() {
        walk(&dom, child, &ws_id, &sss_id, &mut lighting, &mut nodes);
    }
    let _ = root;

    Ok(ProjectDto {
        id: Uuid::new_v4().to_string().to_uppercase(),
        name: fallback_name.to_string(),
        lighting,
        nodes,
    })
}

fn build_weak_dom(project: &ProjectDto) -> WeakDom {
    let mut dom = WeakDom::new(InstanceBuilder::new("DataModel"));
    let root = dom.root_ref();

    let ws_ref = dom.insert(root, InstanceBuilder::new("Workspace").with_name("Workspace"));
    let lighting_ref = dom.insert(
        root,
        InstanceBuilder::new("Lighting")
            .with_name("Lighting")
            .with_property("ClockTime", project.lighting.clock_time as f32)
            .with_property("Brightness", project.lighting.brightness as f32),
    );
    let _ = lighting_ref;
    let sss_ref = dom.insert(
        root,
        InstanceBuilder::new("ServerScriptService").with_name("ServerScriptService"),
    );

    let mut id_map: HashMap<String, Ref> = HashMap::new();
    for node in &project.nodes {
        match node.kind.as_str() {
            "Part" | "SpawnLocation" => {
                let cls = if node.kind == "SpawnLocation" {
                    "SpawnLocation"
                } else if node.shape == "Wedge" {
                    "WedgePart"
                } else {
                    "Part"
                };
                let cf = CFrame::new(
                    Vector3::new(node.position.x, node.position.y, node.position.z),
                    euler_deg_to_matrix(&node.rotation),
                );
                let builder = InstanceBuilder::new(cls)
                    .with_name(&node.name)
                    .with_property("CFrame", cf)
                    .with_property("size", Vector3::new(node.size.x, node.size.y, node.size.z))
                    .with_property(
                        "Color",
                        Color3::new(node.color.r as f32, node.color.g as f32, node.color.b as f32),
                    )
                    .with_property("Transparency", node.transparency as f32)
                    .with_property("Anchored", node.anchored)
                    .with_property("CanCollide", node.can_collide)
                    .with_property("CastShadow", node.cast_shadow);
                let r = dom.insert(ws_ref, builder);
                id_map.insert(node.id.clone(), r);
            }
            "PointLight" => {
                let builder = InstanceBuilder::new("PointLight")
                    .with_name(&node.name)
                    .with_property("Brightness", (node.light_intensity / 1000.0) as f32)
                    .with_property("Range", node.light_range as f32)
                    .with_property(
                        "Color",
                        Color3::new(node.color.r as f32, node.color.g as f32, node.color.b as f32),
                    );
                let r = dom.insert(ws_ref, builder);
                id_map.insert(node.id.clone(), r);
            }
            "Script" => {
                let builder = InstanceBuilder::new("Script")
                    .with_name(&node.name)
                    .with_property("Source", node.script_source.clone());
                let r = dom.insert(sss_ref, builder);
                id_map.insert(node.id.clone(), r);
            }
            _ => {}
        }
    }
    let _ = id_map;
    dom
}

pub fn encode_rbxl(project: &ProjectDto) -> Result<Vec<u8>, String> {
    let dom = build_weak_dom(project);
    let roots = dom.root().children().to_vec();
    let mut out = Vec::new();
    rbx_binary::to_writer(&mut out, &dom, &roots)
        .map_err(|e| format!("Error exportando binario .rbxl: {e}"))?;
    Ok(out)
}

pub fn encode_rbxlx(project: &ProjectDto) -> Result<Vec<u8>, String> {
    let dom = build_weak_dom(project);
    let roots = dom.root().children().to_vec();
    let mut out = Vec::new();
    rbx_xml::to_writer_default(&mut out, &dom, &roots)
        .map_err(|e| format!("Error exportando XML .rbxlx: {e}"))?;
    Ok(out)
}
