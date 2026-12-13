pub mod luau_vm;
pub mod rbx_io;

use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::slice;

use rbx_io::ProjectDto;

#[repr(C)]
pub struct ArmaxBuffer {
    pub ptr: *mut u8,
    pub len: usize,
    pub cap: usize,
}

fn to_c_string(s: String) -> *mut c_char {
    CString::new(s)
        .unwrap_or_else(|_| CString::new("{}").unwrap())
        .into_raw()
}

#[no_mangle]
pub extern "C" fn armax_core_version() -> *mut c_char {
    to_c_string(format!("ArmaxCore {} (Luau VM + rbx_binary)", env!("CARGO_PKG_VERSION")))
}

/// Imports binary (.rbxl / .rbxm) or XML (.rbxlx / .rbxmx) bytes and returns JSON ProjectDto.
#[no_mangle]
pub unsafe extern "C" fn armax_import_place(
    data: *const u8,
    len: usize,
    fallback_name: *const c_char,
) -> *mut c_char {
    if data.is_null() || len == 0 {
        return to_c_string(r#"{"error":"Archivo vacío"}"#.to_string());
    }
    let bytes = slice::from_raw_parts(data, len);
    let name = if fallback_name.is_null() {
        "ImportedPlace".to_string()
    } else {
        CStr::from_ptr(fallback_name).to_string_lossy().into_owned()
    };

    match rbx_io::decode_roblox_bytes(bytes, &name) {
        Ok(project) => to_c_string(serde_json::to_string(&project).unwrap_or_else(|_| "{}".into())),
        Err(err) => to_c_string(serde_json::json!({ "error": err }).to_string()),
    }
}

/// Executes all Luau scripts in the given ProjectDto JSON using the real Luau VM.
#[no_mangle]
pub unsafe extern "C" fn armax_run_luau(project_json: *const c_char) -> *mut c_char {
    if project_json.is_null() {
        return to_c_string(r#"{"ok":false,"logs":[{"level":"error","message":"JSON nulo"}]}"#.into());
    }
    let raw = CStr::from_ptr(project_json).to_string_lossy();
    let project: ProjectDto = match serde_json::from_str(&raw) {
        Ok(p) => p,
        Err(e) => {
            return to_c_string(
                serde_json::json!({
                    "ok": false,
                    "logs": [{ "level": "error", "message": format!("JSON inválido: {e}") }],
                    "animations": []
                })
                .to_string(),
            );
        }
    };
    let res = luau_vm::run_all_luau_scripts(project);
    to_c_string(serde_json::to_string(&res).unwrap_or_else(|_| "{}".into()))
}

/// Exports ProjectDto JSON to real binary .rbxl bytes.
#[no_mangle]
pub unsafe extern "C" fn armax_export_rbxl(project_json: *const c_char) -> ArmaxBuffer {
    if project_json.is_null() {
        return ArmaxBuffer { ptr: std::ptr::null_mut(), len: 0, cap: 0 };
    }
    let raw = CStr::from_ptr(project_json).to_string_lossy();
    let Ok(project) = serde_json::from_str::<ProjectDto>(&raw) else {
        return ArmaxBuffer { ptr: std::ptr::null_mut(), len: 0, cap: 0 };
    };
    match rbx_io::encode_rbxl(&project) {
        Ok(mut vec) => {
            let buf = ArmaxBuffer {
                ptr: vec.as_mut_ptr(),
                len: vec.len(),
                cap: vec.capacity(),
            };
            std::mem::forget(vec);
            buf
        }
        Err(_) => ArmaxBuffer { ptr: std::ptr::null_mut(), len: 0, cap: 0 },
    }
}

#[no_mangle]
pub unsafe extern "C" fn armax_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = CString::from_raw(ptr);
    }
}

#[no_mangle]
pub unsafe extern "C" fn armax_free_buffer(buf: ArmaxBuffer) {
    if !buf.ptr.is_null() && buf.cap > 0 {
        let _ = Vec::from_raw_parts(buf.ptr, buf.len, buf.cap);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use rbx_io::{LightingDto, NodeDto, RgbaDto, Vec3Dto};

    fn sample_project() -> ProjectDto {
        ProjectDto {
            id: "PROJ-1".into(),
            name: "TestPlace".into(),
            lighting: LightingDto::default(),
            nodes: vec![
                NodeDto {
                    id: "WS-1".into(),
                    name: "Workspace".into(),
                    kind: "Workspace".into(),
                    parent_id: None,
                    shape: "Block".into(),
                    position: Vec3Dto::default(),
                    size: Vec3Dto { x: 4.0, y: 1.0, z: 4.0 },
                    rotation: Vec3Dto::default(),
                    color: RgbaDto::default(),
                    material: "Plastic".into(),
                    transparency: 0.0,
                    anchored: true,
                    can_collide: true,
                    cast_shadow: true,
                    light_intensity: 1000.0,
                    light_range: 24.0,
                    script_source: String::new(),
                },
                NodeDto {
                    id: "LT-1".into(),
                    name: "Lighting".into(),
                    kind: "Lighting".into(),
                    parent_id: None,
                    shape: "Block".into(),
                    position: Vec3Dto::default(),
                    size: Vec3Dto { x: 4.0, y: 1.0, z: 4.0 },
                    rotation: Vec3Dto::default(),
                    color: RgbaDto::default(),
                    material: "Plastic".into(),
                    transparency: 0.0,
                    anchored: true,
                    can_collide: true,
                    cast_shadow: true,
                    light_intensity: 1000.0,
                    light_range: 24.0,
                    script_source: String::new(),
                },
                NodeDto {
                    id: "SCR-1".into(),
                    name: "MainScript".into(),
                    kind: "Script".into(),
                    parent_id: Some("WS-1".into()),
                    shape: "Block".into(),
                    position: Vec3Dto::default(),
                    size: Vec3Dto { x: 4.0, y: 1.0, z: 4.0 },
                    rotation: Vec3Dto::default(),
                    color: RgbaDto::default(),
                    material: "Plastic".into(),
                    transparency: 0.0,
                    anchored: true,
                    can_collide: true,
                    cast_shadow: true,
                    light_intensity: 1000.0,
                    light_range: 24.0,
                    script_source: r#"
                        -- Real Luau code with typed syntax & loops!
                        local total: number = 0
                        for i = 1, 3 do
                            total += i
                            local p = Instance.new("Part")
                            p.Name = "Step" .. tostring(i)
                            p.Position = Vector3.new(i * 4, i * 2, 0)
                            p.Color = Color3.fromRGB(0, 200, 255)
                            p.Material = "Neon"
                        end
                        print("Luau real creó partes, suma =", total)
                        spin("Step1", 0, 90, 0)
                    "#
                    .into(),
                },
            ],
        }
    }

    #[test]
    fn real_luau_vm_creates_parts_and_runs_typed_luau() {
        let res = luau_vm::run_all_luau_scripts(sample_project());
        assert!(res.ok, "Luau errors: {:?}", res.logs);
        assert!(res.project.nodes.iter().any(|n| n.name == "Step3" && n.material == "Neon"));
        assert!(res.logs.iter().any(|l| l.message.contains("suma = 6")));
        assert_eq!(res.animations.len(), 1);
    }

    #[test]
    fn binary_rbxl_roundtrip_works() {
        let res = luau_vm::run_all_luau_scripts(sample_project());
        let rbxl = rbx_io::encode_rbxl(&res.project).expect("encode .rbxl");
        assert!(rbxl.starts_with(b"<roblox!"));
        let decoded = rbx_io::decode_roblox_bytes(&rbxl, "Roundtrip").expect("decode .rbxl");
        assert!(decoded.nodes.iter().any(|n| n.name == "Step2"));
    }
}
