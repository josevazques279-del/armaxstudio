import SwiftUI
import SceneKit

struct Viewport3DView: UIViewRepresentable {
    @ObservedObject var store: StudioStore

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = context.coordinator.scene
        scnView.allowsCameraControl = true
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.backgroundColor = UIColor(red: 0.11, green: 0.13, blue: 0.17, alpha: 1.0)
        scnView.delegate = context.coordinator
        scnView.isPlaying = true

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)
        context.coordinator.scnView = scnView
        context.coordinator.syncScene(store: store)
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.store = store
        context.coordinator.updateRenderSnapshot(
            isPlaying: store.isPlaying,
            moveInput: store.moveInput,
            animations: store.activeAnimations
        )
        uiView.allowsCameraControl = !store.isPlaying

        if context.coordinator.lastRevision != store.sceneRevision || context.coordinator.lastIsPlaying != store.isPlaying {
            context.coordinator.syncScene(store: store)
        }
        if context.coordinator.lastSelectedId != store.selectedNodeId {
            context.coordinator.updateSelectionHighlight(selectedId: store.selectedNodeId, isPlaying: store.isPlaying)
        }
        if context.coordinator.lastFocusNonce != store.focusCameraNonce {
            context.coordinator.lastFocusNonce = store.focusCameraNonce
            context.coordinator.focusOnSelected(selectedId: store.selectedNodeId)
        }
        if context.coordinator.lastJumpNonce != store.jumpTriggerNonce {
            context.coordinator.lastJumpNonce = store.jumpTriggerNonce
            context.coordinator.triggerJump(isPlaying: store.isPlaying)
        }
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        var store: StudioStore
        let scene = SCNScene()
        weak var scnView: SCNView?

        var lastRevision: Int = -1
        var lastSelectedId: UUID?
        var lastIsPlaying: Bool = false
        var lastFocusNonce: Int = 0
        var lastJumpNonce: Int = 0

        // Thread-safe render snapshot read on SceneKit's render callback
        private let stateLock = NSLock()
        private var renderIsPlaying: Bool = false
        private var renderMoveInput: CGVector = .zero
        private var renderAnimations: [ScriptAnimation] = []
        private var renderNameToNode: [String: SCNNode] = [:]

        private let worldRoot = SCNNode()
        private let cameraNode = SCNNode()
        private let sunNode = SCNNode()
        private let ambientNode = SCNNode()
        private var selectionWireNode: SCNNode?
        private var playerNode: SCNNode?
        private var nodeLookup: [UUID: SCNNode] = [:]
        private var baseYLookup: [String: Float] = [:]
        private var playElapsed: TimeInterval = 0
        private var lastUpdateTime: TimeInterval = 0

        init(store: StudioStore) {
            self.store = store
            super.init()
            setupBaseScene()
        }

        func updateRenderSnapshot(isPlaying: Bool, moveInput: CGVector, animations: [ScriptAnimation]) {
            stateLock.lock()
            renderIsPlaying = isPlaying
            renderMoveInput = moveInput
            renderAnimations = animations
            stateLock.unlock()
        }

        private func setupBaseScene() {
            scene.rootNode.addChildNode(worldRoot)

            cameraNode.camera = SCNCamera()
            cameraNode.camera?.zNear = 0.1
            cameraNode.camera?.zFar = 600
            cameraNode.position = SCNVector3(18, 14, 22)
            cameraNode.look(at: SCNVector3(0, 0, 0))
            scene.rootNode.addChildNode(cameraNode)

            let sun = SCNLight()
            sun.type = .directional
            sun.castsShadow = true
            sun.shadowMode = .deferred
            sun.shadowRadius = 3
            sun.shadowSampleCount = 8
            sun.intensity = 1000
            sunNode.light = sun
            sunNode.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
            scene.rootNode.addChildNode(sunNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.intensity = 350
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)
        }

        @MainActor
        func syncScene(store: StudioStore) {
            lastRevision = store.sceneRevision
            lastIsPlaying = store.isPlaying
            playElapsed = 0
            lastUpdateTime = 0

            worldRoot.childNodes.forEach { $0.removeFromParentNode() }
            nodeLookup.removeAll()
            baseYLookup.removeAll()
            playerNode = nil

            var nameMap: [String: SCNNode] = [:]
            if let project = store.activeProject {
                applyLighting(project.lighting)

                for item in project.nodes where item.kind.is3DObject {
                    let scnNode = makeSceneNode(for: item, physicsActive: store.isPlaying)
                    worldRoot.addChildNode(scnNode)
                    nodeLookup[item.id] = scnNode
                    baseYLookup[item.name] = item.position.y
                    nameMap[item.name] = scnNode
                }

                if store.isPlaying {
                    spawnPlayer(in: project)
                } else {
                    updateSelectionHighlight(selectedId: store.selectedNodeId, isPlaying: false)
                }
            }

            stateLock.lock()
            renderIsPlaying = store.isPlaying
            renderMoveInput = store.moveInput
            renderAnimations = store.activeAnimations
            renderNameToNode = nameMap
            stateLock.unlock()
        }

        private func applyLighting(_ settings: LightingSettings) {
            let t = settings.clockTime
            let isNight = t < 6.0 || t > 19.5
            let isSunset = (t >= 6.0 && t < 8.0) || (t > 17.5 && t <= 19.5)

            if isNight {
                scene.background.contents = UIColor(red: 0.05, green: 0.06, blue: 0.12, alpha: 1.0)
                sunNode.light?.color = UIColor(red: 0.55, green: 0.65, blue: 0.95, alpha: 1.0)
                sunNode.light?.intensity = CGFloat(350 * settings.brightness)
                ambientNode.light?.intensity = CGFloat(180 * settings.brightness)
            } else if isSunset {
                scene.background.contents = UIColor(red: 0.88, green: 0.48, blue: 0.32, alpha: 1.0)
                sunNode.light?.color = UIColor(red: 1.0, green: 0.72, blue: 0.45, alpha: 1.0)
                sunNode.light?.intensity = CGFloat(850 * settings.brightness)
                ambientNode.light?.intensity = CGFloat(320 * settings.brightness)
            } else {
                scene.background.contents = UIColor(red: 0.45, green: 0.72, blue: 0.96, alpha: 1.0)
                sunNode.light?.color = UIColor.white
                sunNode.light?.intensity = CGFloat(1100 * settings.brightness)
                ambientNode.light?.intensity = CGFloat(420 * settings.brightness)
            }

            let angle = Float((t - 6.0) / 12.0 * Double.pi)
            sunNode.eulerAngles = SCNVector3(-max(0.25, sin(angle) * 1.25), cos(angle) * 0.9, 0)

            if settings.fogEnabled {
                scene.fogStartDistance = 20
                scene.fogEndDistance = 120
                scene.fogColor = scene.background.contents as? UIColor ?? .darkGray
            } else {
                scene.fogStartDistance = 0
                scene.fogEndDistance = 0
            }
        }

        private func makeSceneNode(for item: SceneNode, physicsActive: Bool) -> SCNNode {
            let node = SCNNode()
            node.name = item.id.uuidString
            node.position = SCNVector3(item.position.x, item.position.y, item.position.z)
            node.eulerAngles = SCNVector3(
                item.rotation.x * .pi / 180,
                item.rotation.y * .pi / 180,
                item.rotation.z * .pi / 180
            )

            if item.kind == .pointLight {
                let light = SCNLight()
                light.type = .omni
                light.color = item.color.uiColor
                light.intensity = CGFloat(item.lightIntensity)
                light.attenuationEndDistance = CGFloat(item.lightRange)
                node.light = light

                if !physicsActive {
                    let gizmo = SCNSphere(radius: 0.45)
                    let mat = SCNMaterial()
                    mat.diffuse.contents = item.color.uiColor
                    mat.emission.contents = item.color.uiColor
                    gizmo.materials = [mat]
                    node.geometry = gizmo
                }
                return node
            }

            let geometry: SCNGeometry
            switch item.shape {
            case .block:
                geometry = SCNBox(
                    width: CGFloat(item.size.x),
                    height: CGFloat(item.size.y),
                    length: CGFloat(item.size.z),
                    chamferRadius: 0.04
                )
            case .sphere:
                let radius = CGFloat(max(item.size.x, item.size.y, item.size.z)) * 0.5
                geometry = SCNSphere(radius: radius)
            case .cylinder:
                let radius = CGFloat(max(item.size.x, item.size.z)) * 0.5
                geometry = SCNCylinder(radius: radius, height: CGFloat(item.size.y))
            case .wedge:
                geometry = SCNPyramid(
                    width: CGFloat(item.size.x),
                    height: CGFloat(item.size.y),
                    length: CGFloat(item.size.z)
                )
            }

            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.diffuse.contents = item.color.uiColor
            mat.transparency = CGFloat(max(0.0, min(1.0, 1.0 - item.transparency)))

            switch item.material {
            case .plastic:
                mat.roughness.contents = 0.55
                mat.metalness.contents = 0.05
            case .smoothPlastic:
                mat.roughness.contents = 0.22
                mat.metalness.contents = 0.05
            case .metal:
                mat.roughness.contents = 0.28
                mat.metalness.contents = 0.88
            case .neon:
                mat.roughness.contents = 0.2
                mat.emission.contents = item.color.uiColor
            case .wood:
                mat.roughness.contents = 0.82
                mat.metalness.contents = 0.0
            case .glass:
                mat.roughness.contents = 0.08
                mat.metalness.contents = 0.1
                mat.transparency = CGFloat(min(mat.transparency, 0.45))
            }

            geometry.materials = [mat]
            node.geometry = geometry
            node.castsShadow = item.castShadow

            if physicsActive && item.canCollide {
                let bodyType: SCNPhysicsBodyType = item.anchored ? .static : .dynamic
                let shape = SCNPhysicsShape(geometry: geometry, options: nil)
                let body = SCNPhysicsBody(type: bodyType, shape: shape)
                body.restitution = 0.1
                body.friction = 0.7
                node.physicsBody = body
            }

            return node
        }

        private func spawnPlayer(in project: StudioProject) {
            let spawn = project.nodes.first(where: { $0.kind == .spawnLocation })
            let startX = spawn?.position.x ?? 0
            let startY = (spawn?.position.y ?? 0) + 3.0
            let startZ = spawn?.position.z ?? 0

            let capsule = SCNCapsule(capRadius: 0.6, height: 2.6)
            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.diffuse.contents = UIColor(red: 0.16, green: 0.62, blue: 0.98, alpha: 1.0)
            capsule.materials = [mat]

            let player = SCNNode(geometry: capsule)
            player.name = "__armax_player__"
            player.position = SCNVector3(startX, startY, startZ)

            let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: capsule, options: nil))
            body.angularVelocityFactor = SCNVector3(0, 0, 0)
            body.friction = 0.5
            body.mass = 1.5
            player.physicsBody = body

            worldRoot.addChildNode(player)
            playerNode = player
        }

        func triggerJump(isPlaying: Bool) {
            guard isPlaying, let body = playerNode?.physicsBody else { return }
            if abs(body.velocity.y) < 0.6 {
                body.applyForce(SCNVector3(0, 12.5, 0), asImpulse: true)
            }
        }

        func updateSelectionHighlight(selectedId: UUID?, isPlaying: Bool) {
            lastSelectedId = selectedId
            selectionWireNode?.removeFromParentNode()
            selectionWireNode = nil

            guard !isPlaying, let id = selectedId, let target = nodeLookup[id] else { return }
            let (minB, maxB) = target.boundingBox
            let w = CGFloat(maxB.x - minB.x) + 0.14
            let h = CGFloat(maxB.y - minB.y) + 0.14
            let l = CGFloat(maxB.z - minB.z) + 0.14
            guard w > 0.15, h > 0.15, l > 0.15 else { return }

            let box = SCNBox(width: w, height: h, length: l, chamferRadius: 0)
            let mat = SCNMaterial()
            mat.diffuse.contents = UIColor.systemCyan.withAlphaComponent(0.22)
            mat.emission.contents = UIColor.systemCyan.withAlphaComponent(0.35)
            mat.fillMode = .lines
            box.materials = [mat]

            let wire = SCNNode(geometry: box)
            wire.position = SCNVector3(
                (minB.x + maxB.x) * 0.5,
                (minB.y + maxB.y) * 0.5,
                (minB.z + maxB.z) * 0.5
            )
            target.addChildNode(wire)
            selectionWireNode = wire
        }

        func focusOnSelected(selectedId: UUID?) {
            guard let id = selectedId, let target = nodeLookup[id], let view = scnView else { return }
            let pos = target.position
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.35
            view.pointOfView?.position = SCNVector3(pos.x + 12, pos.y + 8, pos.z + 12)
            view.pointOfView?.look(at: pos)
            SCNTransaction.commit()
        }

        @MainActor
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard !store.isPlaying, let view = scnView else { return }
            let pt = gesture.location(in: view)
            let hits = view.hitTest(pt, options: [SCNHitTestOption.searchMode: SCNHitTestSearchMode.closest.rawValue])
            for hit in hits {
                if let name = hit.node.name, let uuid = UUID(uuidString: name) {
                    self.store.selectedNodeId = uuid
                    return
                }
            }
        }

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            stateLock.lock()
            let playing = renderIsPlaying
            let input = renderMoveInput
            let animations = renderAnimations
            let nameMap = renderNameToNode
            stateLock.unlock()

            guard playing else { return }
            let dt: Float
            if lastUpdateTime == 0 {
                dt = 1.0 / 60.0
            } else {
                dt = Float(min(0.05, max(0.001, time - lastUpdateTime)))
            }
            lastUpdateTime = time
            playElapsed += TimeInterval(dt)

            if let player = playerNode, let body = player.physicsBody {
                let speed: Float = 11.0
                let vx = Float(input.dx) * speed
                let vz = Float(input.dy) * speed
                body.velocity = SCNVector3(vx, body.velocity.y, vz)

                let p = player.presentation.position
                let camTarget = SCNVector3(p.x, p.y + 7.5, p.z + 14.0)
                cameraNode.position = SCNVector3(
                    cameraNode.position.x + (camTarget.x - cameraNode.position.x) * 0.12,
                    cameraNode.position.y + (camTarget.y - cameraNode.position.y) * 0.12,
                    cameraNode.position.z + (camTarget.z - cameraNode.position.z) * 0.12
                )
                cameraNode.look(at: SCNVector3(p.x, p.y + 1.0, p.z))
                scnView?.pointOfView = cameraNode
            }

            for anim in animations {
                switch anim {
                case let .spin(nodeName, rx, ry, rz):
                    if let scn = nameMap[nodeName] {
                        scn.eulerAngles.x += rx * (.pi / 180) * dt
                        scn.eulerAngles.y += ry * (.pi / 180) * dt
                        scn.eulerAngles.z += rz * (.pi / 180) * dt
                    }
                case let .bob(nodeName, amplitude, speed):
                    if let scn = nameMap[nodeName], let baseY = baseYLookup[nodeName] {
                        scn.position.y = baseY + sin(Float(playElapsed) * speed) * amplitude
                    }
                }
            }
        }
    }
}
