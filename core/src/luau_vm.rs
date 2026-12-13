use std::sync::{Arc, Mutex};

use mlua::{Lua, MetaMethod, UserData, UserDataFields, UserDataMethods, Value};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::rbx_io::{NodeDto, ProjectDto, RgbaDto, Vec3Dto};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LogEntryDto {
    pub level: String,
    pub message: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
pub enum AnimDto {
    Spin {
        #[serde(rename = "nodeName")]
        node_name: String,
        rx: f32,
        ry: f32,
        rz: f32,
    },
    Bob {
        #[serde(rename = "nodeName")]
        node_name: String,
        amplitude: f32,
        speed: f32,
    },
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LuauRunResponse {
    pub ok: bool,
    pub project: ProjectDto,
    pub logs: Vec<LogEntryDto>,
    pub animations: Vec<AnimDto>,
}

#[derive(Clone)]
struct SharedState {
    project: Arc<Mutex<ProjectDto>>,
    logs: Arc<Mutex<Vec<LogEntryDto>>>,
    animations: Arc<Mutex<Vec<AnimDto>>>,
}

#[derive(Clone, Copy)]
struct LuaVec3(f32, f32, f32);

impl UserData for LuaVec3 {
    fn add_fields<F: UserDataFields<Self>>(fields: &mut F) {
        fields.add_field_method_get("X", |_, this| Ok(this.0));
        fields.add_field_method_get("Y", |_, this| Ok(this.1));
        fields.add_field_method_get("Z", |_, this| Ok(this.2));
        fields.add_field_method_get("Magnitude", |_, this| {
            Ok((this.0 * this.0 + this.1 * this.1 + this.2 * this.2).sqrt())
        });
    }

    fn add_methods<M: UserDataMethods<Self>>(methods: &mut M) {
        methods.add_meta_method(MetaMethod::Add, |_, a, b: mlua::UserDataRef<LuaVec3>| {
            Ok(LuaVec3(a.0 + b.0, a.1 + b.1, a.2 + b.2))
        });
        methods.add_meta_method(MetaMethod::Sub, |_, a, b: mlua::UserDataRef<LuaVec3>| {
            Ok(LuaVec3(a.0 - b.0, a.1 - b.1, a.2 - b.2))
        });
        methods.add_meta_method(MetaMethod::Mul, |_, a, s: f32| {
            Ok(LuaVec3(a.0 * s, a.1 * s, a.2 * s))
        });
        methods.add_meta_method(MetaMethod::ToString, |_, this, ()| {
            Ok(format!("Vector3({}, {}, {})", this.0, this.1, this.2))
        });
    }
}

#[derive(Clone, Copy)]
struct LuaColor3(f64, f64, f64);

impl UserData for LuaColor3 {
    fn add_fields<F: UserDataFields<Self>>(fields: &mut F) {
        fields.add_field_method_get("R", |_, this| Ok(this.0));
        fields.add_field_method_get("G", |_, this| Ok(this.1));
        fields.add_field_method_get("B", |_, this| Ok(this.2));
    }

    fn add_methods<M: UserDataMethods<Self>>(methods: &mut M) {
        methods.add_meta_method(MetaMethod::ToString, |_, this, ()| {
            Ok(format!("Color3({:.2}, {:.2}, {:.2})", this.0, this.1, this.2))
        });
    }
}

#[derive(Clone)]
struct LuaInstance {
    id: String,
    state: SharedState,
}

impl UserData for LuaInstance {
    fn add_fields<F: UserDataFields<Self>>(fields: &mut F) {
        fields.add_field_method_get("Name", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| n.name.clone())
                .unwrap_or_default())
        });
        fields.add_field_method_set("Name", |_, this, val: String| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.name = val;
            }
            Ok(())
        });

        fields.add_field_method_get("ClassName", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| n.kind.clone())
                .unwrap_or_default())
        });

        fields.add_field_method_get("Position", |_, this| {
            let p = this.state.project.lock().unwrap();
            let v = p
                .nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| LuaVec3(n.position.x, n.position.y, n.position.z))
                .unwrap_or(LuaVec3(0.0, 0.0, 0.0));
            Ok(v)
        });
        fields.add_field_method_set("Position", |_, this, val: mlua::UserDataRef<LuaVec3>| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.position = Vec3Dto { x: val.0, y: val.1, z: val.2 };
            }
            Ok(())
        });

        fields.add_field_method_get("Size", |_, this| {
            let p = this.state.project.lock().unwrap();
            let v = p
                .nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| LuaVec3(n.size.x, n.size.y, n.size.z))
                .unwrap_or(LuaVec3(4.0, 1.0, 4.0));
            Ok(v)
        });
        fields.add_field_method_set("Size", |_, this, val: mlua::UserDataRef<LuaVec3>| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.size = Vec3Dto {
                    x: val.0.max(0.25),
                    y: val.1.max(0.25),
                    z: val.2.max(0.25),
                };
            }
            Ok(())
        });

        fields.add_field_method_get("Rotation", |_, this| {
            let p = this.state.project.lock().unwrap();
            let v = p
                .nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| LuaVec3(n.rotation.x, n.rotation.y, n.rotation.z))
                .unwrap_or(LuaVec3(0.0, 0.0, 0.0));
            Ok(v)
        });
        fields.add_field_method_set("Rotation", |_, this, val: mlua::UserDataRef<LuaVec3>| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.rotation = Vec3Dto { x: val.0, y: val.1, z: val.2 };
            }
            Ok(())
        });

        fields.add_field_method_get("Color", |_, this| {
            let p = this.state.project.lock().unwrap();
            let c = p
                .nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| LuaColor3(n.color.r, n.color.g, n.color.b))
                .unwrap_or(LuaColor3(0.64, 0.64, 0.65));
            Ok(c)
        });
        fields.add_field_method_set("Color", |_, this, val: mlua::UserDataRef<LuaColor3>| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.color = RgbaDto { r: val.0, g: val.1, b: val.2, a: 1.0 };
            }
            Ok(())
        });

        fields.add_field_method_get("Transparency", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes.iter().find(|n| n.id == this.id).map(|n| n.transparency).unwrap_or(0.0))
        });
        fields.add_field_method_set("Transparency", |_, this, val: f64| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.transparency = val.clamp(0.0, 1.0);
            }
            Ok(())
        });

        fields.add_field_method_get("Anchored", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes.iter().find(|n| n.id == this.id).map(|n| n.anchored).unwrap_or(true))
        });
        fields.add_field_method_set("Anchored", |_, this, val: bool| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.anchored = val;
            }
            Ok(())
        });

        fields.add_field_method_get("CanCollide", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes.iter().find(|n| n.id == this.id).map(|n| n.can_collide).unwrap_or(true))
        });
        fields.add_field_method_set("CanCollide", |_, this, val: bool| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.can_collide = val;
            }
            Ok(())
        });

        fields.add_field_method_get("Material", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.nodes
                .iter()
                .find(|n| n.id == this.id)
                .map(|n| n.material.clone())
                .unwrap_or_else(|| "Plastic".to_string()))
        });
        fields.add_field_method_set("Material", |_, this, val: String| {
            let mut p = this.state.project.lock().unwrap();
            if let Some(n) = p.nodes.iter_mut().find(|n| n.id == this.id) {
                n.material = val;
            }
            Ok(())
        });

        fields.add_field_method_get("ClockTime", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.lighting.clock_time)
        });
        fields.add_field_method_set("ClockTime", |_, this, val: f64| {
            let mut p = this.state.project.lock().unwrap();
            p.lighting.clock_time = val.clamp(0.0, 24.0);
            Ok(())
        });

        fields.add_field_method_get("Brightness", |_, this| {
            let p = this.state.project.lock().unwrap();
            Ok(p.lighting.brightness)
        });
        fields.add_field_method_set("Brightness", |_, this, val: f64| {
            let mut p = this.state.project.lock().unwrap();
            p.lighting.brightness = val.clamp(0.1, 3.0);
            Ok(())
        });
    }

    fn add_methods<M: UserDataMethods<Self>>(methods: &mut M) {
        methods.add_method("FindFirstChild", |_, this, name: String| {
            let p = this.state.project.lock().unwrap();
            let found = p.nodes.iter().find(|n| n.name == name).map(|n| LuaInstance {
                id: n.id.clone(),
                state: this.state.clone(),
            });
            Ok(found)
        });

        methods.add_method("GetChildren", |_, this, ()| {
            let p = this.state.project.lock().unwrap();
            let list: Vec<LuaInstance> = p
                .nodes
                .iter()
                .filter(|n| n.parent_id.as_deref() == Some(this.id.as_str()))
                .map(|n| LuaInstance {
                    id: n.id.clone(),
                    state: this.state.clone(),
                })
                .collect();
            Ok(list)
        });

        methods.add_method("Destroy", |_, this, ()| {
            let mut p = this.state.project.lock().unwrap();
            p.nodes.retain(|n| n.id != this.id);
            Ok(())
        });
    }
}

fn format_lua_args(args: mlua::Variadic<Value>) -> String {
    args.into_iter()
        .map(|v| match v {
            Value::Nil => "nil".to_string(),
            Value::Boolean(b) => b.to_string(),
            Value::Integer(i) => i.to_string(),
            Value::Number(n) => format!("{n}"),
            Value::String(s) => s.to_string_lossy().to_string(),
            other => format!("{other:?}"),
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Runs every Script in the project inside the real Luau VM with Roblox-style APIs.
pub fn run_all_luau_scripts(project: ProjectDto) -> LuauRunResponse {
    let scripts: Vec<(String, String)> = project
        .nodes
        .iter()
        .filter(|n| n.kind == "Script")
        .map(|n| (n.name.clone(), n.script_source.clone()))
        .collect();

    let state = SharedState {
        project: Arc::new(Mutex::new(project)),
        logs: Arc::new(Mutex::new(Vec::new())),
        animations: Arc::new(Mutex::new(Vec::new())),
    };

    let lua = Lua::new();
    let _ = lua.set_memory_limit(64 * 1024 * 1024);

    if let Err(e) = install_armax_globals(&lua, state.clone()) {
        state.logs.lock().unwrap().push(LogEntryDto {
            level: "error".to_string(),
            message: format!("Error inicializando Luau VM: {e}"),
        });
    } else {
        for (name, src) in scripts {
            if src.trim().is_empty() {
                continue;
            }
            if let Err(err) = lua.load(&src).set_name(&name).exec() {
                state.logs.lock().unwrap().push(LogEntryDto {
                    level: "error".to_string(),
                    message: format!("[{name}] {err}"),
                });
            }
        }
    }

    let final_project = state.project.lock().unwrap().clone();
    let final_logs = state.logs.lock().unwrap().clone();
    let final_anims = state.animations.lock().unwrap().clone();
    let ok = !final_logs.iter().any(|l| l.level == "error");

    LuauRunResponse {
        ok,
        project: final_project,
        logs: final_logs,
        animations: final_anims,
    }
}

fn install_armax_globals(lua: &Lua, state: SharedState) -> mlua::Result<()> {
    let g = lua.globals();

    // print(...)
    {
        let logs = state.logs.clone();
        g.set(
            "print",
            lua.create_function(move |_, args: mlua::Variadic<Value>| {
                logs.lock().unwrap().push(LogEntryDto {
                    level: "print".to_string(),
                    message: format_lua_args(args),
                });
                Ok(())
            })?,
        )?;
    }

    // warn(...)
    {
        let logs = state.logs.clone();
        g.set(
            "warn",
            lua.create_function(move |_, args: mlua::Variadic<Value>| {
                logs.lock().unwrap().push(LogEntryDto {
                    level: "warning".to_string(),
                    message: format_lua_args(args),
                });
                Ok(())
            })?,
        )?;
    }

    // Vector3.new(x, y, z)
    let vec3_tbl = lua.create_table()?;
    vec3_tbl.set(
        "new",
        lua.create_function(|_, (x, y, z): (Option<f32>, Option<f32>, Option<f32>)| {
            Ok(LuaVec3(x.unwrap_or(0.0), y.unwrap_or(0.0), z.unwrap_or(0.0)))
        })?,
    )?;
    g.set("Vector3", vec3_tbl)?;

    // Color3.new(r, g, b) & Color3.fromRGB(r, g, b)
    let color3_tbl = lua.create_table()?;
    color3_tbl.set(
        "new",
        lua.create_function(|_, (r, g, b): (Option<f64>, Option<f64>, Option<f64>)| {
            Ok(LuaColor3(r.unwrap_or(0.0), g.unwrap_or(0.0), b.unwrap_or(0.0)))
        })?,
    )?;
    color3_tbl.set(
        "fromRGB",
        lua.create_function(|_, (r, g, b): (Option<f64>, Option<f64>, Option<f64>)| {
            Ok(LuaColor3(
                r.unwrap_or(0.0) / 255.0,
                g.unwrap_or(0.0) / 255.0,
                b.unwrap_or(0.0) / 255.0,
            ))
        })?,
    )?;
    g.set("Color3", color3_tbl)?;

    // Instance.new(className)
    let inst_tbl = lua.create_table()?;
    {
        let st = state.clone();
        inst_tbl.set(
            "new",
            lua.create_function(move |_, class_name: String| {
                let mut p = st.project.lock().unwrap();
                let ws_id = p
                    .nodes
                    .iter()
                    .find(|n| n.kind == "Workspace")
                    .map(|n| n.id.clone());
                let kind = match class_name.as_str() {
                    "SpawnLocation" => "SpawnLocation",
                    "PointLight" => "PointLight",
                    "Script" => "Script",
                    _ => "Part",
                };
                let id = Uuid::new_v4().to_string().to_uppercase();
                let count = p.nodes.len() + 1;
                p.nodes.push(NodeDto {
                    id: id.clone(),
                    name: format!("{class_name}{count}"),
                    kind: kind.to_string(),
                    parent_id: ws_id,
                    shape: if class_name == "WedgePart" {
                        "Wedge".to_string()
                    } else {
                        "Block".to_string()
                    },
                    position: Vec3Dto { x: 0.0, y: 3.0, z: 0.0 },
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
                });
                Ok(LuaInstance {
                    id,
                    state: st.clone(),
                })
            })?,
        )?;
    }
    g.set("Instance", inst_tbl)?;

    // workspace & game:GetService(...)
    let (ws_id, lighting_id) = {
        let p = state.project.lock().unwrap();
        (
            p.nodes
                .iter()
                .find(|n| n.kind == "Workspace")
                .map(|n| n.id.clone())
                .unwrap_or_default(),
            p.nodes
                .iter()
                .find(|n| n.kind == "Lighting")
                .map(|n| n.id.clone())
                .unwrap_or_default(),
        )
    };

    g.set(
        "workspace",
        LuaInstance {
            id: ws_id.clone(),
            state: state.clone(),
        },
    )?;

    let game_tbl = lua.create_table()?;
    {
        let st = state.clone();
        let ws = ws_id.clone();
        let lt = lighting_id.clone();
        game_tbl.set(
            "GetService",
            lua.create_function(move |_, (_self, svc): (Value, String)| {
                let id = match svc.as_str() {
                    "Lighting" => lt.clone(),
                    _ => ws.clone(),
                };
                Ok(LuaInstance {
                    id,
                    state: st.clone(),
                })
            })?,
        )?;
    }
    g.set("game", game_tbl)?;

    // Convenience scene animation helpers: spin(name, rx, ry, rz) & bob(name, amp, speed)
    {
        let anims = state.animations.clone();
        g.set(
            "spin",
            lua.create_function(move |_, (name, rx, ry, rz): (String, f32, f32, f32)| {
                anims.lock().unwrap().push(AnimDto::Spin {
                    node_name: name,
                    rx,
                    ry,
                    rz,
                });
                Ok(())
            })?,
        )?;
    }
    {
        let anims = state.animations.clone();
        g.set(
            "bob",
            lua.create_function(move |_, (name, amplitude, speed): (String, f32, f32)| {
                anims.lock().unwrap().push(AnimDto::Bob {
                    node_name: name,
                    amplitude,
                    speed,
                });
                Ok(())
            })?,
        )?;
    }

    Ok(())
}
