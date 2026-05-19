local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local Debris           = game:GetService("Debris")
local SoundService     = game:GetService("SoundService")
local TweenService     = game:GetService("TweenService")

local LocalPlayer      = Players.LocalPlayer
local Character        = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local Humanoid         = Character:WaitForChild("Humanoid")
local HumanoidRootPart = Character:WaitForChild("HumanoidRootPart")
local Camera           = Workspace.CurrentCamera

-- ================================================================
--  ACTIVATION TOGGLE  (master on/off switch)
-- ================================================================
local ANCIENTS_ACTIVE = true   -- toggled by the GUI button

-- ================================================================
--  KILL DEFAULT ROBLOX ANIMATOR
-- ================================================================
local Animate = Character:FindFirstChild("Animate")
if Animate then Animate.Enabled = false end

task.defer(function()
    local Animator = Humanoid:FindFirstChildOfClass("Animator")
    if Animator then
        for _, track in ipairs(Animator:GetPlayingAnimationTracks()) do
            track:Stop(0)
        end
    end
end)

local Animator = Humanoid:WaitForChild("Animator")

-- ================================================================
--  ANIMATION IDs
-- ================================================================
local IDS = {
    Idle1      = "rbxassetid://124899786546830",
    Idle2      = "rbxassetid://106478797012127",
    Walk       = "rbxassetid://99355175263624",
    PreAttack  = "rbxassetid://131932871829356",
    Attack     = "rbxassetid://117091076592246",
    RangeBeam  = "rbxassetid://108540721793164",
}

-- ================================================================
--  SOUND IDs
-- ================================================================
local SFX = {
    HitSound        = "rbxassetid://9118136556",
    AttackSoundEnd  = "rbxassetid://9118136556",
    FireballLaunch  = "rbxassetid://9118136556",
    FireballExplode = "rbxassetid://9118136556",
}

-- ================================================================
--  BLEND CONFIG
-- ================================================================
local FADE_DEFAULT = 0.20
local FADE_WALK    = 0.15
local FADE_ATTACK  = 0.10

local I2_SPEED      = 0.3
local I2_LOOP_START = 0.13
local I2_LOOP_END   = 0.27

local IDLE_MIN = 6
local IDLE_MAX = 12

-- ================================================================
--  HIT STAGGER CONFIG
-- ================================================================
local STAGGER_DURATION = 2.0
local STAGGER_INTERVAL = 0.05
local STAGGER_RADIUS   = 2.5
local LIFT_HEIGHT      = 3.0

-- ================================================================
--  SWORD LUNGE CONFIG
-- ================================================================
local SWORD_DETECT_RANGE = 20
local SWORD_LUNGE_SPEED  = 80
local SWORD_ANIM_SPEED   = 1.0

-- ================================================================
--  RANGE BEAM CONFIG  (G key sustained volley)
-- ================================================================
local BEAM_DURATION    = 5
local BEAM_FIRE_RATE   = 0.055
local BEAM_SPEED       = 240
local BEAM_RANGE       = 280
local BEAM_WIDTH       = 1.6
local BEAM_LENGTH      = 20
local BEAM_SPREAD      = 0.5
local BEAM_HIT_CD      = 0.8
local BEAM_SNAP_CD     = 0.8
local BEAM_SHAKE_RATE  = 0.05
local BEAM_SHAKE_AMP   = 1.0

-- ================================================================
--  SINGLE BEAM CONFIG  (V key)
-- ================================================================
local VBEAM_SPEED        = 240
local VBEAM_RANGE        = 280
local VBEAM_WIDTH        = 1.6
local VBEAM_LENGTH       = 20
local VBEAM_DETECT_RANGE = 20

-- SNAP: put us INSIDE the target then nudge forward through them
local VBEAM_SNAP_OFFSET  = 0.0   -- 0 = inside the target's HRP
local VBEAM_NUDGE_DIST   = 2.5   -- studs we push through
local VBEAM_NUDGE_TIME   = 0.25  -- seconds for the nudge

-- ================================================================
--  FIREBALL CONFIG  (B key)
-- ================================================================
local FIREBALL_SPEED        = 180
local FIREBALL_RANGE        = 260
local FIREBALL_WIDTH        = 2.2
local FIREBALL_LENGTH       = 8
local FIREBALL_DETECT_RANGE = 20
local FIREBALL_HIT_RADIUS   = 5.5

local FIREBALL_SNAP_OFFSET  = 0.0
local FIREBALL_NUDGE_DIST   = 2.5
local FIREBALL_NUDGE_TIME   = 0.25

-- ================================================================
--  LEAN CONFIG
-- ================================================================
local BEAM_LEAN_PITCH  = 8
local BEAM_LEAN_SPEED  = 5

-- ================================================================
--  SOUND HELPER
-- ================================================================
local function playSound(id, parent, volume, pitch)
    local s = Instance.new("Sound")
    s.SoundId            = id
    s.Volume             = volume or 1
    s.PlaybackSpeed      = pitch  or 1
    s.RollOffMaxDistance = 60
    s.Parent             = parent or HumanoidRootPart
    s:Play()
    Debris:AddItem(s, 4)
    return s
end

-- ================================================================
--  LOAD ANIMATIONS
-- ================================================================
local function loadAnim(id, looped, priority)
    local anim       = Instance.new("Animation")
    anim.AnimationId = id
    local track      = Animator:LoadAnimation(anim)
    anim:Destroy()
    track.Looped   = looped
    track.Priority = priority
    return track
end

local T = {
    idle1      = loadAnim(IDS.Idle1,      true,  Enum.AnimationPriority.Idle),
    idle2      = loadAnim(IDS.Idle2,      false, Enum.AnimationPriority.Idle),
    walk       = loadAnim(IDS.Walk,       true,  Enum.AnimationPriority.Movement),
    preAttack  = loadAnim(IDS.PreAttack,  false, Enum.AnimationPriority.Action),
    attack     = loadAnim(IDS.Attack,     false, Enum.AnimationPriority.Action),
    rangeBeam  = loadAnim(IDS.RangeBeam,  true,  Enum.AnimationPriority.Action4),
}

-- ================================================================
--  STATE
-- ================================================================
local State = {
    IDLE        = "IDLE",
    WALK        = "WALK",
    PRE_ATTACK  = "PRE_ATTACK",
    ATTACK      = "ATTACK",
    RANGE_BEAM  = "RANGE_BEAM",
    SINGLE_BEAM = "SINGLE_BEAM",
    FIREBALL    = "FIREBALL",
}

local currentState     = nil
local lockedState      = false
local idleTimer        = 0
local idleSwapAt       = math.random(IDLE_MIN, IDLE_MAX)
local currentIdleTrack = nil
local isStaggering     = false
local isBeaming        = false
local lastHealth       = Humanoid.Health

local originalWalkSpeed = Humanoid.WalkSpeed
local originalJumpPower = Humanoid.JumpPower

local function lockMovement()
    if not Humanoid then return end
    originalWalkSpeed = originalWalkSpeed or Humanoid.WalkSpeed
    originalJumpPower = originalJumpPower or Humanoid.JumpPower
    Humanoid.WalkSpeed = 0
    Humanoid.JumpPower = 0
end

local function unlockMovement()
    if not Humanoid then return end
    Humanoid.WalkSpeed = originalWalkSpeed or 16
    Humanoid.JumpPower = originalJumpPower or 50
end

local function forceUnlock()
    lockedState  = false
    isBeaming    = false
    isStaggering = false
    unlockMovement()
    print("🔓 Force Unlocked")
end

-- ================================================================
--  PARTICLE SETUP HELPERS
-- ================================================================
local function getHand(name, fallback)
    return Character:FindFirstChild(name) or Character:FindFirstChild(fallback)
end

local LeftHand  = getHand("LeftHand",  "Left Arm")
local RightHand = getHand("RightHand", "Right Arm")

local function makeHandParticle(parent)
    local att    = Instance.new("Attachment")
    att.Position = Vector3.new(0, 0, 0)
    att.Parent   = parent

    local glow               = Instance.new("ParticleEmitter")
    glow.Name                = "AncientGlow"
    glow.Parent              = att
    glow.Texture             = "rbxassetid://6101261905"
    glow.Color               = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 230,  80)),
        ColorSequenceKeypoint.new(0.15, Color3.fromRGB(255, 200,  20)),
        ColorSequenceKeypoint.new(0.40, Color3.fromRGB(255, 255, 130)),
        ColorSequenceKeypoint.new(0.65, Color3.fromRGB(255, 240, 160)),
        ColorSequenceKeypoint.new(0.85, Color3.fromRGB(230, 180,  60)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(180, 130,  30)),
    })
    glow.LightEmission       = 1.00
    glow.LightInfluence      = 0.00
    glow.Lifetime            = NumberRange.new(0.5, 2.2)
    glow.Rate                = 85
    glow.Size                = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.10, 0.55),
        NumberSequenceKeypoint.new(0.40, 0.80),
        NumberSequenceKeypoint.new(0.70, 0.50),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    glow.Transparency        = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.90),
        NumberSequenceKeypoint.new(0.08, 0.05),
        NumberSequenceKeypoint.new(0.50, 0.35),
        NumberSequenceKeypoint.new(0.80, 0.70),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    glow.Speed               = NumberRange.new(0.3, 3.0)
    glow.SpreadAngle         = Vector2.new(90, 90)
    glow.EmissionDirection   = Enum.NormalId.Top
    glow.RotSpeed            = NumberRange.new(-90, 90)
    glow.Rotation            = NumberRange.new(0, 360)
    glow.Acceleration        = Vector3.new(0, 3.5, 0)
    glow.Enabled             = false

    local sparks             = Instance.new("ParticleEmitter")
    sparks.Name              = "AncientSparks"
    sparks.Parent            = att
    sparks.Texture           = "rbxassetid://6101261905"
    sparks.Color             = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 255, 220)),
        ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220,  40)),
        ColorSequenceKeypoint.new(0.60, Color3.fromRGB(240, 140,   5)),
        ColorSequenceKeypoint.new(0.85, Color3.fromRGB(180,  80,   0)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB( 80,  30,   0)),
    })
    sparks.LightEmission     = 1.00
    sparks.LightInfluence    = 0.00
    sparks.Lifetime          = NumberRange.new(0.10, 0.80)
    sparks.Rate              = 55
    sparks.Size              = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.05, 0.18),
        NumberSequenceKeypoint.new(0.40, 0.12),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    sparks.Transparency      = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.40),
        NumberSequenceKeypoint.new(0.25, 0.00),
        NumberSequenceKeypoint.new(0.80, 0.60),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    sparks.Speed             = NumberRange.new(3.0, 10.0)
    sparks.SpreadAngle       = Vector2.new(160, 160)
    sparks.RotSpeed          = NumberRange.new(-200, 200)
    sparks.Rotation          = NumberRange.new(0, 360)
    sparks.Acceleration      = Vector3.new(0, 5.0, 0)
    sparks.Enabled           = false

    local wisps              = Instance.new("ParticleEmitter")
    wisps.Name               = "AncientWisps"
    wisps.Parent             = att
    wisps.Texture            = "rbxassetid://6101261905"
    wisps.Color              = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 255, 240)),
        ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 230, 120)),
        ColorSequenceKeypoint.new(0.70, Color3.fromRGB(220, 170,  60)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(160, 100,  20)),
    })
    wisps.LightEmission      = 0.90
    wisps.LightInfluence     = 0.05
    wisps.Lifetime           = NumberRange.new(1.5, 4.0)
    wisps.Rate               = 18
    wisps.Size               = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.20, 0.65),
        NumberSequenceKeypoint.new(0.60, 0.45),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    wisps.Transparency       = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 1.00),
        NumberSequenceKeypoint.new(0.15, 0.20),
        NumberSequenceKeypoint.new(0.65, 0.55),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    wisps.Speed              = NumberRange.new(0.1, 1.2)
    wisps.SpreadAngle        = Vector2.new(50, 50)
    wisps.EmissionDirection  = Enum.NormalId.Top
    wisps.RotSpeed           = NumberRange.new(-45, 45)
    wisps.Rotation           = NumberRange.new(0, 360)
    wisps.Acceleration       = Vector3.new(0, 1.5, 0)
    wisps.Enabled            = false

    local core               = Instance.new("ParticleEmitter")
    core.Name                = "AncientCore"
    core.Parent              = att
    core.Texture             = "rbxassetid://6101261905"
    core.Color               = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.30, Color3.fromRGB(255, 250, 180)),
        ColorSequenceKeypoint.new(0.60, Color3.fromRGB(255, 230,  80)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 200,  10)),
    })
    core.LightEmission       = 1.00
    core.LightInfluence      = 0.00
    core.Lifetime            = NumberRange.new(0.06, 0.20)
    core.Rate                = 120
    core.Size                = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.30),
        NumberSequenceKeypoint.new(0.50, 0.20),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    core.Transparency        = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.60, 0.50),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    core.Speed               = NumberRange.new(0.0, 0.5)
    core.SpreadAngle         = Vector2.new(180, 180)
    core.RotSpeed            = NumberRange.new(-360, 360)
    core.Rotation            = NumberRange.new(0, 360)
    core.Enabled             = false

    local ring               = Instance.new("ParticleEmitter")
    ring.Name                = "AncientRing"
    ring.Parent              = att
    ring.Texture             = "rbxassetid://6101261905"
    ring.Color               = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 240, 100)),
        ColorSequenceKeypoint.new(0.50, Color3.fromRGB(255, 165,   0)),
        ColorSequenceKeypoint.new(1.00, Color3.fromRGB(200,  80,   0)),
    })
    ring.LightEmission       = 0.95
    ring.LightInfluence      = 0.02
    ring.Lifetime            = NumberRange.new(0.25, 0.75)
    ring.Rate                = 30
    ring.Size                = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.00),
        NumberSequenceKeypoint.new(0.12, 0.70),
        NumberSequenceKeypoint.new(0.50, 0.35),
        NumberSequenceKeypoint.new(1.00, 0.00),
    })
    ring.Transparency        = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 0.70),
        NumberSequenceKeypoint.new(0.10, 0.00),
        NumberSequenceKeypoint.new(0.70, 0.55),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    ring.Speed               = NumberRange.new(4.0, 12.0)
    ring.SpreadAngle         = Vector2.new(360, 360)
    ring.RotSpeed            = NumberRange.new(-300, 300)
    ring.Rotation            = NumberRange.new(0, 360)
    ring.Acceleration        = Vector3.new(0, -1.0, 0)
    ring.Enabled             = false

    local handLight          = Instance.new("PointLight")
    handLight.Color          = Color3.fromRGB(255, 210, 60)
    handLight.Brightness     = 0
    handLight.Range          = 14
    handLight.Parent         = att

    return { glow = glow, sparks = sparks, wisps = wisps, core = core, ring = ring, light = handLight }
end

local leftParticles  = LeftHand  and makeHandParticle(LeftHand)  or nil
local rightParticles = RightHand and makeHandParticle(RightHand) or nil

-- ================================================================
--  ORBITAL SWIRL PARTICLES
-- ================================================================
local SWIRL_RADIUS    = 3.2
local SWIRL_RPM_FAST  = 90
local SWIRL_RPM_MID   = -55
local SWIRL_RPM_OUTER = 28
local ROOT_ATT_COUNT  = 12

local swirlAttachments = { fast = {}, mid = {}, outer = {}, trail = {} }
local swirlRotConn     = nil

local function makeSwirlEmitter(att, layer)
    local e = Instance.new("ParticleEmitter")
    e.Parent = att
    if layer == "fast" then
        e.Name = "SwirlFast"; e.Texture = "rbxassetid://6101261905"
        e.Color = ColorSequence.new({ColorSequenceKeypoint.new(0.00,Color3.fromRGB(255,255,140)),ColorSequenceKeypoint.new(0.25,Color3.fromRGB(255,230, 40)),ColorSequenceKeypoint.new(0.60,Color3.fromRGB(255,160,  5)),ColorSequenceKeypoint.new(0.85,Color3.fromRGB(200, 90,  0)),ColorSequenceKeypoint.new(1.00,Color3.fromRGB(100, 40,  0))})
        e.LightEmission=1.0; e.LightInfluence=0.00; e.Lifetime=NumberRange.new(0.08,0.45); e.Rate=35
        e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.08,0.22),NumberSequenceKeypoint.new(0.50,0.14),NumberSequenceKeypoint.new(1,0)})
        e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.70),NumberSequenceKeypoint.new(0.15,0.00),NumberSequenceKeypoint.new(0.70,0.40),NumberSequenceKeypoint.new(1,1)})
        e.Speed=NumberRange.new(0.5,4.0); e.SpreadAngle=Vector2.new(25,25); e.EmissionDirection=Enum.NormalId.Top
        e.RotSpeed=NumberRange.new(-300,300); e.Rotation=NumberRange.new(0,360); e.Acceleration=Vector3.new(0,2.5,0)
    elseif layer == "mid" then
        e.Name = "SwirlMid"; e.Texture = "rbxassetid://6101261905"
        e.Color = ColorSequence.new({ColorSequenceKeypoint.new(0.00,Color3.fromRGB(255,200, 60)),ColorSequenceKeypoint.new(0.30,Color3.fromRGB(255,130, 10)),ColorSequenceKeypoint.new(0.65,Color3.fromRGB(200, 70,  5)),ColorSequenceKeypoint.new(1.00,Color3.fromRGB( 80, 25,  0))})
        e.LightEmission=0.90; e.LightInfluence=0.05; e.Lifetime=NumberRange.new(0.50,1.50); e.Rate=20
        e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.12,0.40),NumberSequenceKeypoint.new(0.55,0.25),NumberSequenceKeypoint.new(1,0)})
        e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.85),NumberSequenceKeypoint.new(0.20,0.10),NumberSequenceKeypoint.new(0.70,0.55),NumberSequenceKeypoint.new(1,1)})
        e.Speed=NumberRange.new(0.2,2.0); e.SpreadAngle=Vector2.new(50,50); e.EmissionDirection=Enum.NormalId.Top
        e.RotSpeed=NumberRange.new(-120,120); e.Rotation=NumberRange.new(0,360); e.Acceleration=Vector3.new(0,3.5,0)
    elseif layer == "outer" then
        e.Name = "SwirlOuter"; e.Texture = "rbxassetid://6101261905"
        e.Color = ColorSequence.new({ColorSequenceKeypoint.new(0.00,Color3.fromRGB(255,255,230)),ColorSequenceKeypoint.new(0.30,Color3.fromRGB(255,240,160)),ColorSequenceKeypoint.new(0.60,Color3.fromRGB(240,200, 90)),ColorSequenceKeypoint.new(0.85,Color3.fromRGB(200,150, 40)),ColorSequenceKeypoint.new(1.00,Color3.fromRGB(120, 80, 10))})
        e.LightEmission=0.75; e.LightInfluence=0.10; e.Lifetime=NumberRange.new(1.2,3.2); e.Rate=10
        e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.18,0.75),NumberSequenceKeypoint.new(0.60,0.50),NumberSequenceKeypoint.new(1,0)})
        e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1.00),NumberSequenceKeypoint.new(0.15,0.20),NumberSequenceKeypoint.new(0.65,0.60),NumberSequenceKeypoint.new(1,1)})
        e.Speed=NumberRange.new(0.1,1.0); e.SpreadAngle=Vector2.new(20,20); e.EmissionDirection=Enum.NormalId.Top
        e.RotSpeed=NumberRange.new(-50,50); e.Rotation=NumberRange.new(0,360); e.Acceleration=Vector3.new(0,1.2,0)
    else
        e.Name = "SwirlTrail"; e.Texture = "rbxassetid://6101261905"
        e.Color = ColorSequence.new({ColorSequenceKeypoint.new(0.00,Color3.fromRGB(255,240, 80)),ColorSequenceKeypoint.new(0.50,Color3.fromRGB(255,180, 20)),ColorSequenceKeypoint.new(1.00,Color3.fromRGB(180,100,  0))})
        e.LightEmission=1.0; e.LightInfluence=0.00; e.Lifetime=NumberRange.new(0.20,0.70); e.Rate=15
        e.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.15),NumberSequenceKeypoint.new(0.50,0.10),NumberSequenceKeypoint.new(1,0)})
        e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.10),NumberSequenceKeypoint.new(0.60,0.60),NumberSequenceKeypoint.new(1,1)})
        e.Speed=NumberRange.new(0.0,0.3); e.SpreadAngle=Vector2.new(5,5); e.EmissionDirection=Enum.NormalId.Top
        e.RotSpeed=NumberRange.new(-60,60); e.Rotation=NumberRange.new(0,360); e.Acceleration=Vector3.new(0,0.5,0)
    end
    e.Enabled = false
    return e
end

do
    local step = (2 * math.pi) / ROOT_ATT_COUNT
    for i = 0, ROOT_ATT_COUNT - 1 do
        local angle = step * i
        local attF = Instance.new("Attachment")
        attF.Position = Vector3.new(math.cos(angle)*SWIRL_RADIUS, -0.5, math.sin(angle)*SWIRL_RADIUS)
        attF.Parent = HumanoidRootPart; makeSwirlEmitter(attF,"fast"); table.insert(swirlAttachments.fast, attF)

        local attM = Instance.new("Attachment")
        attM.Position = Vector3.new(math.cos(angle+math.pi/ROOT_ATT_COUNT)*(SWIRL_RADIUS+0.6), 0.8, math.sin(angle+math.pi/ROOT_ATT_COUNT)*(SWIRL_RADIUS+0.6))
        attM.Parent = HumanoidRootPart; makeSwirlEmitter(attM,"mid"); table.insert(swirlAttachments.mid, attM)

        local attO = Instance.new("Attachment")
        attO.Position = Vector3.new(math.cos(angle)*(SWIRL_RADIUS+1.2), 2.2, math.sin(angle)*(SWIRL_RADIUS+1.2))
        attO.Parent = HumanoidRootPart; makeSwirlEmitter(attO,"outer"); table.insert(swirlAttachments.outer, attO)

        local attT = Instance.new("Attachment")
        attT.Position = Vector3.new(math.cos(angle+step/2)*(SWIRL_RADIUS+0.3), 1.2, math.sin(angle+step/2)*(SWIRL_RADIUS+0.3))
        attT.Parent = HumanoidRootPart; makeSwirlEmitter(attT,"trail"); table.insert(swirlAttachments.trail, attT)
    end
end

local swirlAngles = { fast = 0, mid = 0, outer = 0, trail = 0 }

local function setSwirlEnabled(enabled)
    for _, att in ipairs(swirlAttachments.fast)  do local e=att:FindFirstChild("SwirlFast")  if e then e.Enabled=enabled end end
    for _, att in ipairs(swirlAttachments.mid)   do local e=att:FindFirstChild("SwirlMid")   if e then e.Enabled=enabled end end
    for _, att in ipairs(swirlAttachments.outer) do local e=att:FindFirstChild("SwirlOuter") if e then e.Enabled=enabled end end
    for _, att in ipairs(swirlAttachments.trail) do local e=att:FindFirstChild("SwirlTrail") if e then e.Enabled=enabled end end

    if enabled and not swirlRotConn then
        swirlRotConn = RunService.Heartbeat:Connect(function(dt)
            swirlAngles.fast  += math.rad(SWIRL_RPM_FAST)  * dt
            swirlAngles.mid   += math.rad(SWIRL_RPM_MID)   * dt
            swirlAngles.outer += math.rad(SWIRL_RPM_OUTER) * dt
            swirlAngles.trail += math.rad(SWIRL_RPM_FAST * 0.6) * dt
            local s = (2*math.pi)/ROOT_ATT_COUNT
            for i,att in ipairs(swirlAttachments.fast)  do local a=swirlAngles.fast +s*(i-1); att.Position=Vector3.new(math.cos(a)*SWIRL_RADIUS,-0.5,math.sin(a)*SWIRL_RADIUS) end
            for i,att in ipairs(swirlAttachments.mid)   do local a=swirlAngles.mid  +s*(i-1)+math.pi/ROOT_ATT_COUNT; att.Position=Vector3.new(math.cos(a)*(SWIRL_RADIUS+0.6),0.8,math.sin(a)*(SWIRL_RADIUS+0.6)) end
            for i,att in ipairs(swirlAttachments.outer) do local a=swirlAngles.outer+s*(i-1); att.Position=Vector3.new(math.cos(a)*(SWIRL_RADIUS+1.2),2.2,math.sin(a)*(SWIRL_RADIUS+1.2)) end
            for i,att in ipairs(swirlAttachments.trail) do local a=swirlAngles.trail+s*(i-1)+s/2; att.Position=Vector3.new(math.cos(a)*(SWIRL_RADIUS+0.3),1.2,math.sin(a)*(SWIRL_RADIUS+0.3)) end
        end)
    elseif not enabled and swirlRotConn then
        swirlRotConn:Disconnect(); swirlRotConn = nil
    end
end

-- ================================================================
--  HAND LIGHT PULSE
-- ================================================================
local lightPulseConn    = nil
local WALK_PARTICLE_RATE = 0.55

local function setHandParticles(enabled, walkMode)
    local rateScale = walkMode and WALK_PARTICLE_RATE or 1.0
    for _, set in ipairs({ leftParticles, rightParticles }) do
        if set then
            set.glow.Enabled   = enabled
            set.sparks.Enabled = enabled
            set.wisps.Enabled  = enabled
            set.core.Enabled   = enabled
            set.ring.Enabled   = enabled
            if enabled then
                set.glow.Rate   = math.floor(85 * rateScale)
                set.sparks.Rate = math.floor(55 * rateScale)
                set.wisps.Rate  = math.floor(18 * rateScale)
                set.core.Rate   = math.floor(120 * rateScale)
                set.ring.Rate   = math.floor(30 * rateScale)
            end
            set.light.Brightness = enabled and 4.0 or 0
        end
    end
    if enabled and not lightPulseConn then
        local phase = 0
        lightPulseConn = RunService.Heartbeat:Connect(function(dt)
            phase += dt * 4.5
            local pulse = math.sin(phase) * 0.5 + 0.5
            local pulse2 = math.sin(phase * 1.7 + 1.0) * 0.5 + 0.5
            for _, set in ipairs({ leftParticles, rightParticles }) do
                if set then
                    set.light.Brightness = 2.5 + pulse * 5.5
                    set.light.Color = Color3.fromRGB(255, math.floor(160+pulse*80), math.floor(20+pulse2*50))
                    set.light.Range = 12 + pulse2 * 6
                end
            end
        end)
    elseif not enabled and lightPulseConn then
        lightPulseConn:Disconnect(); lightPulseConn = nil
    end
end

local function setIdleVFX(enabled)
    setHandParticles(enabled, false)
    setSwirlEnabled(enabled)
end

local function setWalkVFX(enabled)
    setHandParticles(enabled, true)
    setSwirlEnabled(enabled)
end

-- ================================================================
--  IDLE 2 FREEZE-FRAME LOOP
-- ================================================================
local idle2Conn = nil

local function stopIdle2()
    if idle2Conn then idle2Conn:Disconnect(); idle2Conn = nil end
    if T.idle2.IsPlaying then T.idle2:Stop(FADE_DEFAULT) end
end

local function startIdle2(fadeIn)
    T.idle2:Play(fadeIn or FADE_DEFAULT)
    T.idle2:AdjustSpeed(I2_SPEED)
    task.defer(function()
        if not T.idle2.IsPlaying then return end
        T.idle2.TimePosition = I2_LOOP_START
        if idle2Conn then idle2Conn:Disconnect() end
        idle2Conn = RunService.Heartbeat:Connect(function()
            if not T.idle2.IsPlaying then
                if idle2Conn then idle2Conn:Disconnect(); idle2Conn = nil end; return
            end
            if T.idle2.TimePosition >= I2_LOOP_END then T.idle2.TimePosition = I2_LOOP_START end
        end)
    end)
end

-- ================================================================
--  HELPERS
-- ================================================================
local function stopAllExcept(keep, fade)
    fade = fade or FADE_DEFAULT
    for _, track in pairs(T) do
        if track ~= keep and track.IsPlaying then track:Stop(fade) end
    end
    if keep ~= T.idle2 then stopIdle2() end
end

local function pickRandomIdle()
    return (math.random() < 0.5) and T.idle1 or T.idle2
end

-- ================================================================
--  ENTER STATES
-- ================================================================
local function enterIdle(force, specificTrack)
    if not force and currentState == State.IDLE then return end
    currentState = State.IDLE; lockedState = false
    unlockMovement(); setIdleVFX(true)
    local chosen = specificTrack or pickRandomIdle()
    currentIdleTrack = chosen
    if chosen == T.idle2 then
        stopAllExcept(T.idle2, FADE_DEFAULT); startIdle2(FADE_DEFAULT)
    else
        stopAllExcept(T.idle1, FADE_DEFAULT)
        if not T.idle1.IsPlaying then T.idle1:Play(FADE_DEFAULT) end
    end
    idleTimer = 0; idleSwapAt = math.random(IDLE_MIN, IDLE_MAX)
end

local function enterWalk()
    if currentState == State.WALK then return end
    currentState = State.WALK; lockedState = false
    setWalkVFX(true)
    stopAllExcept(T.walk, FADE_WALK)
    if not T.walk.IsPlaying then T.walk:Play(FADE_WALK) end
end

-- ================================================================
--  HIT STAGGER
-- ================================================================
local function doStagger()
    if isBeaming or isStaggering then return end
    isStaggering = true; lockedState = true; lockMovement()

    for _, track in pairs(T) do if track and track.IsPlaying then track:Stop(FADE_ATTACK) end end
    stopIdle2(); startIdle2(FADE_ATTACK); setIdleVFX(true)

    local originCFrame = HumanoidRootPart.CFrame
    local elapsed = 0; local lastJitterTime = 0
    local conn
    conn = RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed >= STAGGER_DURATION then
            conn:Disconnect(); isStaggering = false
            HumanoidRootPart.CFrame = originCFrame
            stopIdle2(); lockedState = false; unlockMovement(); enterIdle(true); return
        end
        if elapsed - lastJitterTime >= STAGGER_INTERVAL then
            lastJitterTime = elapsed
            local rx=(math.random()*2-1)*STAGGER_RADIUS; local rz=(math.random()*2-1)*STAGGER_RADIUS
            local ry=LIFT_HEIGHT+(math.random()*0.6-0.3)
            local tilt=CFrame.Angles(math.rad((math.random()*2-1)*10),math.rad((math.random()*2-1)*12),math.rad((math.random()*2-1)*8))
            HumanoidRootPart.CFrame = CFrame.new(originCFrame.Position+Vector3.new(rx,ry,rz)) * (HumanoidRootPart.CFrame.Rotation*tilt)
        end
    end)
end

-- ================================================================
--  SHARED LASER SPAWNER
-- ================================================================
local Head = Character:WaitForChild("Head")
local beamSpawnAtt = Instance.new("Attachment")
beamSpawnAtt.Position = Vector3.new(0, 0.5, -0.7)
beamSpawnAtt.Parent = Head

local beamHitCooldowns  = {}
local beamSnapCooldowns = {}

local function canHitTarget(op)    local l=beamHitCooldowns[op];  return not l or (tick()-l)>=BEAM_HIT_CD  end
local function recordBeamHit(op)   beamHitCooldowns[op]=tick()  end
local function canSnapToTarget(op) local l=beamSnapCooldowns[op]; return not l or (tick()-l)>=BEAM_SNAP_CD end
local function recordSnap(op)      beamSnapCooldowns[op]=tick() end

local beamRayParams = RaycastParams.new()
beamRayParams.FilterType = Enum.RaycastFilterType.Exclude
beamRayParams.FilterDescendantsInstances = { Character }

-- ================================================================
--  SNAP-INSIDE + NUDGE FORWARD  (shared by V and B)
-- ================================================================
local function snapInsideAndNudge(targetHRP, nudgeDist, nudgeTime)
    -- Teleport directly into the target
    local dir = (HumanoidRootPart.Position - targetHRP.Position)
    local dirUnit = dir.Magnitude > 0.01 and dir.Unit or -HumanoidRootPart.CFrame.LookVector
    local yaw = math.atan2(-dirUnit.X, -dirUnit.Z)

    -- Place us AT the target's position (inside them)
    HumanoidRootPart.CFrame = CFrame.new(targetHRP.Position) * CFrame.Angles(0, yaw, 0)

    -- Nudge forward through them over nudgeTime seconds
    local nudgeDir = -dirUnit  -- direction pointing through/past the target
    local elapsed = 0
    local nudgeConn
    nudgeConn = RunService.Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed >= nudgeTime then
            nudgeConn:Disconnect(); return
        end
        local step = nudgeDir * (nudgeDist / nudgeTime) * dt
        if HumanoidRootPart and HumanoidRootPart.Parent then
            HumanoidRootPart.CFrame = HumanoidRootPart.CFrame + step
        else
            nudgeConn:Disconnect()
        end
    end)
end

local function beamSnapToTarget(targetChar, leanDeg)
    local tHRP = targetChar:FindFirstChild("HumanoidRootPart")
    if not tHRP then return end
    local origCF   = HumanoidRootPart.CFrame
    local dir      = (HumanoidRootPart.Position - tHRP.Position).Unit
    if dir.Magnitude < 0.01 then dir = -HumanoidRootPart.CFrame.LookVector end
    local finalPos = tHRP.Position + dir * 4.8
    local yaw      = math.atan2(-dir.X, -dir.Z)
    HumanoidRootPart.CFrame = CFrame.new(finalPos) * CFrame.Angles(0,yaw,0) * CFrame.Angles(math.rad(leanDeg or BEAM_LEAN_PITCH),0,0)
    Humanoid.WalkSpeed = 95; Humanoid:MoveTo(finalPos)
    task.delay(0.45, function()
        if not Humanoid or not Humanoid.Parent then return end
        Humanoid.WalkSpeed = 0; HumanoidRootPart.CFrame = origCF; Humanoid:MoveTo(origCF.Position)
    end)
    recordSnap(Players:GetPlayerFromCharacter(targetChar))
end

local function spawnLaser(spawnPos, shootDir, cfg, onHit)
    cfg = cfg or {}
    local width  = cfg.width  or BEAM_WIDTH
    local len    = cfg.length or BEAM_LENGTH
    local speed  = cfg.speed  or BEAM_SPEED
    local range  = cfg.range  or BEAM_RANGE

    local rod = Instance.new("Part")
    rod.Name="AncientLaser"; rod.Size=Vector3.new(width,width,len); rod.Anchored=true
    rod.CanCollide=false; rod.CastShadow=false; rod.Material=Enum.Material.Neon
    rod.Color=Color3.fromRGB(255,230,0)

    local glow = Instance.new("Part")
    glow.Size=Vector3.new(width*3.0,width*3.0,len); glow.Anchored=true; glow.CanCollide=false
    glow.CastShadow=false; glow.Material=Enum.Material.Neon
    glow.Color=Color3.fromRGB(255,200,0); glow.Transparency=0.78

    local light = Instance.new("PointLight")
    light.Color=Color3.fromRGB(255,220,0); light.Brightness=12; light.Range=28; light.Parent=rod

    local att=Instance.new("Attachment"); att.Parent=rod
    local pe=Instance.new("ParticleEmitter"); pe.Parent=att
    pe.Texture="rbxassetid://6101261905"
    pe.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,200)),ColorSequenceKeypoint.new(0.4,Color3.fromRGB(255,210,0)),ColorSequenceKeypoint.new(0.8,Color3.fromRGB(255,140,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(180,60,0))})
    pe.LightEmission=1.0; pe.Lifetime=NumberRange.new(0.05,0.22); pe.Rate=140
    pe.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,width*1.8),NumberSequenceKeypoint.new(0.4,width*1.2),NumberSequenceKeypoint.new(1,0)})
    pe.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.5,0.3),NumberSequenceKeypoint.new(1,1)})
    pe.Speed=NumberRange.new(0,0.5)

    local pe2=Instance.new("ParticleEmitter"); pe2.Parent=att
    pe2.Texture="rbxassetid://6101261905"
    pe2.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,255)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,240,100)),ColorSequenceKeypoint.new(1,Color3.fromRGB(255,180,0))})
    pe2.LightEmission=1.0; pe2.Lifetime=NumberRange.new(0.03,0.12); pe2.Rate=60
    pe2.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.12),NumberSequenceKeypoint.new(0.5,0.06),NumberSequenceKeypoint.new(1,0)})
    pe2.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.7,0.5),NumberSequenceKeypoint.new(1,1)})
    pe2.Speed=NumberRange.new(2,8); pe2.SpreadAngle=Vector2.new(30,30)

    rod.Parent=Workspace; glow.Parent=Workspace

    local function updateParts(pos)
        local cf=CFrame.lookAt(pos, pos+shootDir); rod.CFrame=cf; glow.CFrame=cf
    end
    updateParts(spawnPos + shootDir*(len/2))

    local travelled=0; local dead=false
    local moveConn
    moveConn = RunService.Heartbeat:Connect(function(dt)
        if dead then moveConn:Disconnect(); rod:Destroy(); glow:Destroy(); return end
        local step=shootDir*speed*dt; local newPos=rod.Position+step; travelled+=step.Magnitude
        local result=Workspace:Raycast(rod.Position, step*2.5, beamRayParams)
        if result then
            dead=true
            local burst=Instance.new("Part"); burst.Size=Vector3.new(0.1,0.1,0.1); burst.Anchored=true
            burst.Transparency=1; burst.Position=result.Position; burst.Parent=Workspace
            local ipe=Instance.new("ParticleEmitter"); ipe.Texture="rbxassetid://6101261905"
            ipe.Color=ColorSequence.new(Color3.fromRGB(255,230,0)); ipe.LightEmission=1
            ipe.Lifetime=NumberRange.new(0.12,0.45); ipe.Rate=0
            ipe.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,width*4),NumberSequenceKeypoint.new(0.5,width*2.5),NumberSequenceKeypoint.new(1,0)})
            ipe.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.5,0.3),NumberSequenceKeypoint.new(1,1)})
            ipe.Speed=NumberRange.new(8,28); ipe.SpreadAngle=Vector2.new(180,180); ipe.Parent=burst; ipe:Emit(48)
            local ipe2=Instance.new("ParticleEmitter"); ipe2.Texture="rbxassetid://6101261905"
            ipe2.Color=ColorSequence.new(Color3.fromRGB(255,255,180)); ipe2.LightEmission=1
            ipe2.Lifetime=NumberRange.new(0.06,0.25); ipe2.Rate=0
            ipe2.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.15),NumberSequenceKeypoint.new(0.5,0.08),NumberSequenceKeypoint.new(1,0)})
            ipe2.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,1)})
            ipe2.Speed=NumberRange.new(14,45); ipe2.SpreadAngle=Vector2.new(180,180); ipe2.Parent=burst; ipe2:Emit(64)
            local bl=Instance.new("PointLight"); bl.Color=Color3.fromRGB(255,220,0); bl.Brightness=20; bl.Range=35; bl.Parent=burst
            Debris:AddItem(burst,0.7)
            if onHit then onHit(result) end
            return
        end
        if travelled>=range then dead=true; return end
        updateParts(newPos)
    end)
    Debris:AddItem(rod,2); Debris:AddItem(glow,2)
end

-- ================================================================
--  RANGE BEAM ATTACK — G key
-- ================================================================
local function fireLaser()
    local spawnPos = beamSpawnAtt.WorldPosition
    local camDir   = Camera.CFrame.LookVector
    local sx = math.rad((math.random()*2-1)*BEAM_SPREAD)
    local sy = math.rad((math.random()*2-1)*BEAM_SPREAD)
    local shootDir = (CFrame.new(Vector3.new(),camDir)*CFrame.Angles(sx,sy,0)).LookVector

    spawnLaser(spawnPos, shootDir, { width=BEAM_WIDTH, length=BEAM_LENGTH, speed=BEAM_SPEED, range=BEAM_RANGE },
        function(result)
            local hitChar = result.Instance:FindFirstAncestorOfClass("Model")
            if hitChar and hitChar ~= Character then
                local player = Players:GetPlayerFromCharacter(hitChar)
                if player and canHitTarget(player) then
                    recordBeamHit(player)
                    if canSnapToTarget(player) then beamSnapToTarget(hitChar, BEAM_LEAN_PITCH) end
                end
            end
        end)
end

local function doRangeBeam()
    if lockedState or isBeaming then return end
    lockedState=true; currentState=State.PRE_ATTACK; setIdleVFX(false); lockMovement()
    stopAllExcept(T.preAttack, FADE_ATTACK); T.preAttack:Play(FADE_ATTACK)

    task.delay(1.1, function()
        if currentState ~= State.PRE_ATTACK or not lockedState then return end
        isBeaming=true; currentState=State.RANGE_BEAM
        setHandParticles(true, false)
        stopAllExcept(T.rangeBeam, FADE_ATTACK); T.rangeBeam:Play(FADE_ATTACK)

        local elapsed=0; local fireAccum=0; local shakeAccum=0; local currentLeanDeg=0
        local fireConn
        fireConn = RunService.Heartbeat:Connect(function(dt)
            elapsed+=dt; fireAccum+=dt; shakeAccum+=dt

            currentLeanDeg = currentLeanDeg + (BEAM_LEAN_PITCH - currentLeanDeg) * math.min(1, BEAM_LEAN_SPEED*dt)

            local rootPos = HumanoidRootPart.Position
            local camLook = Camera.CFrame.LookVector
            local yaw = math.atan2(-camLook.X, -camLook.Z)

            HumanoidRootPart.CFrame = CFrame.new(rootPos)
                * CFrame.Angles(0, yaw, 0)
                * CFrame.Angles(-math.rad(currentLeanDeg), 0, 0)

            if shakeAccum >= BEAM_SHAKE_RATE then
                shakeAccum=0
                local dx=(math.random()*2-1)*BEAM_SHAKE_AMP; local dz=(math.random()*2-1)*BEAM_SHAKE_AMP
                local dy=(math.random()*2-1)*(BEAM_SHAKE_AMP*0.4)
                local rot=HumanoidRootPart.CFrame.Rotation
                HumanoidRootPart.CFrame = CFrame.new(rootPos+Vector3.new(dx,dy,dz)) * rot
            end

            if fireAccum >= BEAM_FIRE_RATE then fireAccum=0; for _=1,3 do fireLaser() end end

            if elapsed >= BEAM_DURATION then
                fireConn:Disconnect(); T.rangeBeam:Stop(FADE_DEFAULT)
                local leanOut=currentLeanDeg; local leanConn
                leanConn = RunService.Heartbeat:Connect(function(dt2)
                    leanOut = leanOut + (0 - leanOut) * math.min(1, BEAM_LEAN_SPEED*dt2)
                    if math.abs(leanOut) < 0.3 then leanConn:Disconnect(); return end
                    local rp=HumanoidRootPart.Position; local cl=Camera.CFrame.LookVector
                    local yw=math.atan2(-cl.X, -cl.Z)
                    HumanoidRootPart.CFrame = CFrame.new(rp)
                        * CFrame.Angles(0, yw, 0)
                        * CFrame.Angles(-math.rad(leanOut), 0, 0)
                end)
                beamHitCooldowns={}; isBeaming=false; isStaggering=false; lockedState=false; unlockMovement(); enterIdle(true)
            end
        end)
    end)
end

-- ================================================================
--  SINGLE BEAM ATTACK — V key
--  Snap INSIDE target, nudge through them, movement stays free.
-- ================================================================
local function doSingleBeam()
    if lockedState then return end
    currentState=State.PRE_ATTACK; lockedState=true; setIdleVFX(false); lockMovement()
    stopAllExcept(T.preAttack, FADE_ATTACK); T.preAttack:Play(FADE_ATTACK)

    local PRE_TIME = T.preAttack.Length * 0.80

    task.delay(PRE_TIME, function()
        if currentState ~= State.PRE_ATTACK then return end
        currentState = State.SINGLE_BEAM

        stopAllExcept(T.rangeBeam, FADE_ATTACK)
        T.rangeBeam:Play(FADE_ATTACK)
        setHandParticles(true, false)

        -- Unlock movement so player can move during/after snap
        lockedState = false
        unlockMovement()

        local currentLeanDeg = 0
        local leanConn = RunService.Heartbeat:Connect(function(dt)
            currentLeanDeg = currentLeanDeg + (BEAM_LEAN_PITCH - currentLeanDeg) * math.min(1, BEAM_LEAN_SPEED*dt)
            local rootPos = HumanoidRootPart.Position
            local camLook = Camera.CFrame.LookVector
            local yaw = math.atan2(-camLook.X, -camLook.Z)
            HumanoidRootPart.CFrame = CFrame.new(rootPos)
                * CFrame.Angles(0, yaw, 0)
                * CFrame.Angles(-math.rad(currentLeanDeg), 0, 0)
        end)

        task.wait(0.18)

        local spawnPos = beamSpawnAtt.WorldPosition
        local shootDir = Camera.CFrame.LookVector

        local HIT_RADIUS    = 4.0
        local hitRegistered = false
        local snapDone      = false

        local function isNearBeam(hrpPos, beamOrigin, dir, travelledDist)
            local toPoint = hrpPos - beamOrigin
            local along   = toPoint:Dot(dir)
            if along < 0 or along > travelledDist then return false end
            local closest = beamOrigin + dir * along
            return (hrpPos - closest).Magnitude <= HIT_RADIUS
        end

        local beamOrigin   = spawnPos
        local travelled    = 0
        local dead         = false

        local rod = Instance.new("Part")
        rod.Name="AncientLaser"; rod.Size=Vector3.new(VBEAM_WIDTH,VBEAM_WIDTH,VBEAM_LENGTH)
        rod.Anchored=true; rod.CanCollide=false; rod.CastShadow=false
        rod.Material=Enum.Material.Neon; rod.Color=Color3.fromRGB(255,230,0)

        local glow = Instance.new("Part")
        glow.Size=Vector3.new(VBEAM_WIDTH*3.0,VBEAM_WIDTH*3.0,VBEAM_LENGTH)
        glow.Anchored=true; glow.CanCollide=false; glow.CastShadow=false
        glow.Material=Enum.Material.Neon; glow.Color=Color3.fromRGB(255,200,0); glow.Transparency=0.78

        local light = Instance.new("PointLight")
        light.Color=Color3.fromRGB(255,210,0); light.Brightness=12; light.Range=28; light.Parent=rod

        local att=Instance.new("Attachment"); att.Parent=rod
        local pe=Instance.new("ParticleEmitter"); pe.Parent=att
        pe.Texture="rbxassetid://6101261905"
        pe.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,200)),ColorSequenceKeypoint.new(0.4,Color3.fromRGB(255,210,0)),ColorSequenceKeypoint.new(0.8,Color3.fromRGB(255,140,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(180,60,0))})
        pe.LightEmission=1.0; pe.Lifetime=NumberRange.new(0.05,0.22); pe.Rate=140
        pe.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,VBEAM_WIDTH*1.8),NumberSequenceKeypoint.new(0.4,VBEAM_WIDTH*1.2),NumberSequenceKeypoint.new(1,0)})
        pe.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.5,0.3),NumberSequenceKeypoint.new(1,1)})
        pe.Speed=NumberRange.new(0,0.5)

        local pe2=Instance.new("ParticleEmitter"); pe2.Parent=att
        pe2.Texture="rbxassetid://6101261905"
        pe2.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,255)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,240,100)),ColorSequenceKeypoint.new(1,Color3.fromRGB(255,180,0))})
        pe2.LightEmission=1.0; pe2.Lifetime=NumberRange.new(0.03,0.12); pe2.Rate=60
        pe2.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.12),NumberSequenceKeypoint.new(0.5,0.06),NumberSequenceKeypoint.new(1,0)})
        pe2.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.7,0.5),NumberSequenceKeypoint.new(1,1)})
        pe2.Speed=NumberRange.new(2,8); pe2.SpreadAngle=Vector2.new(30,30)

        rod.Parent=Workspace; glow.Parent=Workspace
        Debris:AddItem(rod,3); Debris:AddItem(glow,3)

        local function updateVisual(pos)
            local cf = CFrame.lookAt(pos, pos+shootDir)
            rod.CFrame=cf; glow.CFrame=cf
        end
        updateVisual(beamOrigin + shootDir*(VBEAM_LENGTH/2))

        local moveConn
        moveConn = RunService.Heartbeat:Connect(function(dt)
            if dead then moveConn:Disconnect(); rod:Destroy(); glow:Destroy(); return end

            local step = shootDir * VBEAM_SPEED * dt
            local newPos = rod.Position + step
            travelled += step.Magnitude

            if not hitRegistered then
                for _, op in ipairs(Players:GetPlayers()) do
                    if op ~= LocalPlayer and op.Character then
                        local oHRP = op.Character:FindFirstChild("HumanoidRootPart")
                        if oHRP and isNearBeam(oHRP.Position, beamOrigin, shootDir, travelled) then
                            hitRegistered = true
                            playSound(SFX.HitSound, HumanoidRootPart, 1, 0.9)

                            -- Burst VFX at hit location
                            local burst=Instance.new("Part"); burst.Size=Vector3.new(0.1,0.1,0.1)
                            burst.Anchored=true; burst.Transparency=1
                            burst.Position=oHRP.Position; burst.Parent=Workspace
                            local ipe=Instance.new("ParticleEmitter"); ipe.Texture="rbxassetid://6101261905"
                            ipe.Color=ColorSequence.new(Color3.fromRGB(255,220,0)); ipe.LightEmission=1
                            ipe.Lifetime=NumberRange.new(0.12,0.45); ipe.Rate=0
                            ipe.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,VBEAM_WIDTH*4),NumberSequenceKeypoint.new(0.5,VBEAM_WIDTH*2.5),NumberSequenceKeypoint.new(1,0)})
                            ipe.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.5,0.3),NumberSequenceKeypoint.new(1,1)})
                            ipe.Speed=NumberRange.new(8,28); ipe.SpreadAngle=Vector2.new(180,180); ipe.Parent=burst; ipe:Emit(48)
                            Debris:AddItem(burst,0.7)

                            -- SNAP INSIDE + NUDGE THROUGH
                            if not snapDone then
                                snapDone = true
                                snapInsideAndNudge(oHRP, VBEAM_NUDGE_DIST, VBEAM_NUDGE_TIME)
                            end
                            break
                        end
                    end
                end
            end

            if travelled >= VBEAM_RANGE then dead = true; return end
            updateVisual(newPos)
        end)

        task.wait(VBEAM_RANGE / VBEAM_SPEED + 0.15)

        leanConn:Disconnect()

        local leanOut = currentLeanDeg
        local easeConn
        easeConn = RunService.Heartbeat:Connect(function(dt2)
            leanOut = leanOut + (0 - leanOut) * math.min(1, BEAM_LEAN_SPEED*dt2)
            if math.abs(leanOut) < 0.3 then easeConn:Disconnect(); return end
            local rp = HumanoidRootPart.Position
            local cl = Camera.CFrame.LookVector
            local yw = math.atan2(-cl.X, -cl.Z)
            HumanoidRootPart.CFrame = CFrame.new(rp)
                * CFrame.Angles(0, yw, 0)
                * CFrame.Angles(-math.rad(leanOut), 0, 0)
        end)

        playSound(SFX.AttackSoundEnd, HumanoidRootPart, 0.85, 0.92)
        T.rangeBeam:Stop(FADE_DEFAULT)
        enterIdle(true)
    end)
end

-- ================================================================
--  FIREBALL ATTACK — B key
--  Snap INSIDE target, nudge through. Same as V.
-- ================================================================
local function spawnFireball(spawnPos, shootDir, onHit)
    local width  = FIREBALL_WIDTH
    local speed  = FIREBALL_SPEED
    local range  = FIREBALL_RANGE

    local ball = Instance.new("Part")
    ball.Name="AncientFireball"; ball.Size=Vector3.new(width*1.5,width*1.5,width*1.5)
    ball.Shape=Enum.PartType.Ball; ball.Anchored=true; ball.CanCollide=false; ball.CastShadow=false
    ball.Material=Enum.Material.Neon; ball.Color=Color3.fromRGB(255,80,0)

    local haze = Instance.new("Part")
    haze.Size=Vector3.new(width*4,width*4,width*4); haze.Shape=Enum.PartType.Ball
    haze.Anchored=true; haze.CanCollide=false; haze.CastShadow=false
    haze.Material=Enum.Material.Neon; haze.Color=Color3.fromRGB(255,50,0); haze.Transparency=0.82

    local light = Instance.new("PointLight")
    light.Color=Color3.fromRGB(255,100,0); light.Brightness=15; light.Range=32; light.Parent=ball

    local att=Instance.new("Attachment"); att.Parent=ball
    local fireCore=Instance.new("ParticleEmitter"); fireCore.Parent=att
    fireCore.Texture="rbxassetid://6101261905"
    fireCore.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,120)),ColorSequenceKeypoint.new(0.20,Color3.fromRGB(255,180,10)),ColorSequenceKeypoint.new(0.50,Color3.fromRGB(255,80,0)),ColorSequenceKeypoint.new(0.80,Color3.fromRGB(180,20,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,5,0))})
    fireCore.LightEmission=1.0; fireCore.Lifetime=NumberRange.new(0.08,0.30); fireCore.Rate=180
    fireCore.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.12,width*2.5),NumberSequenceKeypoint.new(0.55,width*1.8),NumberSequenceKeypoint.new(1,0)})
    fireCore.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.80),NumberSequenceKeypoint.new(0.10,0.00),NumberSequenceKeypoint.new(0.55,0.40),NumberSequenceKeypoint.new(1,1)})
    fireCore.Speed=NumberRange.new(0.5,3.0); fireCore.SpreadAngle=Vector2.new(180,180)
    fireCore.RotSpeed=NumberRange.new(-200,200); fireCore.Acceleration=Vector3.new(0,2.5,0)

    local embers=Instance.new("ParticleEmitter"); embers.Parent=att
    embers.Texture="rbxassetid://6101261905"
    embers.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,200)),ColorSequenceKeypoint.new(0.30,Color3.fromRGB(255,200,50)),ColorSequenceKeypoint.new(0.65,Color3.fromRGB(200,60,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(60,5,0))})
    embers.LightEmission=1.0; embers.Lifetime=NumberRange.new(0.15,0.55); embers.Rate=90
    embers.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.08,0.22),NumberSequenceKeypoint.new(1,0)})
    embers.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.30),NumberSequenceKeypoint.new(0.20,0.00),NumberSequenceKeypoint.new(1,1)})
    embers.Speed=NumberRange.new(4,14); embers.SpreadAngle=Vector2.new(180,180)
    embers.RotSpeed=NumberRange.new(-300,300); embers.Acceleration=Vector3.new(0,5,0)

    ball.Parent=Workspace; haze.Parent=Workspace
    Debris:AddItem(ball,4); Debris:AddItem(haze,4)

    local function updatePos(pos)
        ball.Position=pos; haze.Position=pos
    end
    updatePos(spawnPos)

    local lightPhase=0
    local lightConn = RunService.Heartbeat:Connect(function(dt)
        lightPhase += dt * 8
        light.Brightness = 12 + math.sin(lightPhase) * 5
        light.Color = Color3.fromRGB(255, math.floor(60+math.sin(lightPhase*1.3)*40), 0)
    end)

    local travelled=0; local dead=false
    local moveConn
    moveConn = RunService.Heartbeat:Connect(function(dt)
        if dead then
            moveConn:Disconnect(); lightConn:Disconnect()
            ball:Destroy(); haze:Destroy()
            return
        end
        local step = shootDir * speed * dt
        local newPos = ball.Position + step
        travelled += step.Magnitude

        local result = Workspace:Raycast(ball.Position, step * 3, beamRayParams)
        if result then
            dead = true
            if onHit then onHit(result, ball.Position) end
            return
        end

        if travelled >= range then
            dead = true
            if onHit then onHit(nil, ball.Position) end
            return
        end
        updatePos(newPos)
    end)
end

local function doFireball()
    if lockedState then return end
    currentState=State.PRE_ATTACK; lockedState=true; setIdleVFX(false); lockMovement()
    stopAllExcept(T.preAttack, FADE_ATTACK); T.preAttack:Play(FADE_ATTACK)

    local PRE_TIME = T.preAttack.Length * 0.80

    task.delay(PRE_TIME, function()
        if currentState ~= State.PRE_ATTACK then return end
        currentState = State.FIREBALL

        stopAllExcept(T.rangeBeam, FADE_ATTACK)
        T.rangeBeam:Play(FADE_ATTACK)

        -- Fire-tinted hand particles
        for _, set in ipairs({ leftParticles, rightParticles }) do
            if set then
                set.glow.Color  = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,120,0)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,60,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(180,20,0))})
                set.sparks.Color = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,200,50)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,80,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(120,10,0))})
                set.core.Color  = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,200)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,140,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(200,40,0))})
                set.light.Color = Color3.fromRGB(255,80,0)
            end
        end
        setHandParticles(true, false)

        lockedState = false
        unlockMovement()

        local currentLeanDeg = 0
        local leanConn = RunService.Heartbeat:Connect(function(dt)
            currentLeanDeg = currentLeanDeg + (BEAM_LEAN_PITCH - currentLeanDeg) * math.min(1, BEAM_LEAN_SPEED*dt)
            local rootPos = HumanoidRootPart.Position
            local camLook = Camera.CFrame.LookVector
            local yaw = math.atan2(-camLook.X, -camLook.Z)
            HumanoidRootPart.CFrame = CFrame.new(rootPos)
                * CFrame.Angles(0, yaw, 0)
                * CFrame.Angles(-math.rad(currentLeanDeg), 0, 0)
        end)

        task.wait(0.18)

        local spawnPos = beamSpawnAtt.WorldPosition
        local shootDir = Camera.CFrame.LookVector
        local snapDone = false

        playSound(SFX.FireballLaunch, HumanoidRootPart, 1.0, 0.85)

        spawnFireball(spawnPos, shootDir, function(result, hitPos)
            -- Proximity check for player hit
            for _, op in ipairs(Players:GetPlayers()) do
                if op ~= LocalPlayer and op.Character then
                    local oHRP = op.Character:FindFirstChild("HumanoidRootPart")
                    if oHRP and (oHRP.Position - (hitPos or beamSpawnAtt.WorldPosition)).Magnitude <= FIREBALL_HIT_RADIUS then
                        playSound(SFX.FireballExplode, HumanoidRootPart, 1.2, 0.75)

                        local burst=Instance.new("Part"); burst.Size=Vector3.new(0.1,0.1,0.1)
                        burst.Anchored=true; burst.Transparency=1
                        burst.Position=oHRP.Position; burst.Parent=Workspace

                        local ex1=Instance.new("ParticleEmitter"); ex1.Texture="rbxassetid://6101261905"
                        ex1.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,100)),ColorSequenceKeypoint.new(0.20,Color3.fromRGB(255,140,0)),ColorSequenceKeypoint.new(0.55,Color3.fromRGB(200,40,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(20,5,0))})
                        ex1.LightEmission=1; ex1.Lifetime=NumberRange.new(0.20,0.80); ex1.Rate=0
                        ex1.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,FIREBALL_WIDTH*6),NumberSequenceKeypoint.new(0.40,FIREBALL_WIDTH*4),NumberSequenceKeypoint.new(1,0)})
                        ex1.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.30,0.20),NumberSequenceKeypoint.new(1,1)})
                        ex1.Speed=NumberRange.new(6,22); ex1.SpreadAngle=Vector2.new(180,180); ex1.Parent=burst; ex1:Emit(72)

                        local ex2=Instance.new("ParticleEmitter"); ex2.Texture="rbxassetid://6101261905"
                        ex2.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,220,50)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,80,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,5,0))})
                        ex2.LightEmission=1; ex2.Lifetime=NumberRange.new(0.30,1.20); ex2.Rate=0
                        ex2.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.18),NumberSequenceKeypoint.new(0.5,0.10),NumberSequenceKeypoint.new(1,0)})
                        ex2.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.6,0.4),NumberSequenceKeypoint.new(1,1)})
                        ex2.Speed=NumberRange.new(12,50); ex2.SpreadAngle=Vector2.new(180,180); ex2.Acceleration=Vector3.new(0,-8,0); ex2.Parent=burst; ex2:Emit(96)

                        local bl=Instance.new("PointLight"); bl.Color=Color3.fromRGB(255,80,0); bl.Brightness=30; bl.Range=45; bl.Parent=burst
                        Debris:AddItem(burst,2.5)

                        -- SNAP INSIDE + NUDGE THROUGH (same as V)
                        if not snapDone then
                            snapDone = true
                            snapInsideAndNudge(oHRP, FIREBALL_NUDGE_DIST, FIREBALL_NUDGE_TIME)
                        end
                        break
                    end
                end
            end

            if result and not snapDone then
                local pos = result.Position
                local burst2=Instance.new("Part"); burst2.Size=Vector3.new(0.1,0.1,0.1)
                burst2.Anchored=true; burst2.Transparency=1; burst2.Position=pos; burst2.Parent=Workspace
                local ipe=Instance.new("ParticleEmitter"); ipe.Texture="rbxassetid://6101261905"
                ipe.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,200,0)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,60,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,5,0))})
                ipe.LightEmission=1; ipe.Lifetime=NumberRange.new(0.15,0.55); ipe.Rate=0
                ipe.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,FIREBALL_WIDTH*3),NumberSequenceKeypoint.new(0.5,FIREBALL_WIDTH*2),NumberSequenceKeypoint.new(1,0)})
                ipe.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.5,0.3),NumberSequenceKeypoint.new(1,1)})
                ipe.Speed=NumberRange.new(5,18); ipe.SpreadAngle=Vector2.new(180,180); ipe.Parent=burst2; ipe:Emit(36)
                local bl2=Instance.new("PointLight"); bl2.Color=Color3.fromRGB(255,80,0); bl2.Brightness=18; bl2.Range=30; bl2.Parent=burst2
                Debris:AddItem(burst2,1.5)
            end
        end)

        task.wait(FIREBALL_RANGE / FIREBALL_SPEED + 0.20)

        leanConn:Disconnect()

        local function resetColours(set)
            if not set then return end
            set.glow.Color  = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,230,80)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,255,130)),ColorSequenceKeypoint.new(1,Color3.fromRGB(180,130,30))})
            set.sparks.Color = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,220)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(240,140,5)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,30,0))})
            set.core.Color  = ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,255)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,250,180)),ColorSequenceKeypoint.new(1,Color3.fromRGB(255,200,10))})
            set.light.Color = Color3.fromRGB(255,210,60)
        end
        resetColours(leftParticles); resetColours(rightParticles)

        local leanOut = currentLeanDeg
        local easeConn
        easeConn = RunService.Heartbeat:Connect(function(dt2)
            leanOut = leanOut + (0 - leanOut) * math.min(1, BEAM_LEAN_SPEED*dt2)
            if math.abs(leanOut) < 0.3 then easeConn:Disconnect(); return end
            local rp = HumanoidRootPart.Position
            local cl = Camera.CFrame.LookVector
            local yw = math.atan2(-cl.X, -cl.Z)
            HumanoidRootPart.CFrame = CFrame.new(rp)
                * CFrame.Angles(0, yw, 0)
                * CFrame.Angles(-math.rad(leanOut), 0, 0)
        end)

        playSound(SFX.AttackSoundEnd, HumanoidRootPart, 0.85, 0.80)
        T.rangeBeam:Stop(FADE_DEFAULT)
        enterIdle(true)
    end)
end

-- ================================================================
--  SWORD ATTACK — LMB
-- ================================================================
local function doSwordAttack()
    if lockedState then return end
    currentState=State.PRE_ATTACK; lockedState=true; setIdleVFX(false); lockMovement()
    stopAllExcept(T.preAttack, FADE_ATTACK); T.preAttack:Play(FADE_ATTACK)

    local PRE_ATTACK_TIME = T.preAttack.Length * 0.95

    task.delay(PRE_ATTACK_TIME, function()
        if currentState ~= State.PRE_ATTACK then return end
        currentState = State.ATTACK
        local originCFrame = HumanoidRootPart.CFrame

        local candidates = {}
        for _, op in ipairs(Players:GetPlayers()) do
            if op ~= LocalPlayer and op.Character then
                local ohrp = op.Character:FindFirstChild("HumanoidRootPart")
                if ohrp then
                    local d = (ohrp.Position - HumanoidRootPart.Position).Magnitude
                    if d <= SWORD_DETECT_RANGE then table.insert(candidates, {character=op.Character, dist=d}) end
                end
            end
        end
        table.sort(candidates, function(a,b) return a.dist < b.dist end)

        local targets = {}
        for i=1, math.min(2, #candidates) do table.insert(targets, candidates[i].character) end

        local function doSwing(destination, hasTarget)
            stopAllExcept(T.attack, FADE_ATTACK); T.attack:Play(FADE_ATTACK); T.attack:AdjustSpeed(SWORD_ANIM_SPEED)
            if destination then Humanoid.WalkSpeed=SWORD_LUNGE_SPEED; Humanoid.JumpPower=0; Humanoid:MoveTo(destination) end

            local swingDone=false
            T.attack.Stopped:Once(function() swingDone=true end)

            if hasTarget then
                local midT = (T.attack.Length / SWORD_ANIM_SPEED) * 0.45
                task.delay(midT, function()
                    if swingDone then return end
                    playSound(SFX.HitSound, HumanoidRootPart, 1, 1)
                end)
            end

            local elapsed=0; local maxWait=T.attack.Length/SWORD_ANIM_SPEED+0.5
            repeat elapsed+=RunService.Heartbeat:Wait() until swingDone or elapsed>=maxWait
            Humanoid.WalkSpeed=0; Humanoid:MoveTo(HumanoidRootPart.Position); RunService.Heartbeat:Wait()
        end

        if #targets == 0 then
            doSwing(nil, false)
        elseif #targets == 1 then
            local tHRP = targets[1]:FindFirstChild("HumanoidRootPart")
            doSwing(tHRP and tHRP.Position or nil, tHRP and tHRP.Parent ~= nil)
            HumanoidRootPart.CFrame = originCFrame
        else
            local tHRP1 = targets[1]:FindFirstChild("HumanoidRootPart")
            local tHRP2 = targets[2]:FindFirstChild("HumanoidRootPart")
            doSwing(tHRP1 and tHRP1.Position or nil, tHRP1 and tHRP1.Parent ~= nil)
            task.wait(0.08)
            doSwing(tHRP2 and tHRP2.Position or nil, tHRP2 and tHRP2.Parent ~= nil)
            HumanoidRootPart.CFrame = originCFrame
        end

        playSound(SFX.AttackSoundEnd, HumanoidRootPart, 0.85, 0.95)
        T.attack:Stop(FADE_ATTACK); lockedState=false; enterIdle(true)
    end)
end

-- ================================================================
--  EGYPTIAN THEME GUI  ✦  "THE ANCIENTS"
-- ================================================================
-- Colours: deep lapis (#1A0F2E → #0D0820), ancient gold (#C9A84C),
--          bright gold (#F5D06B), blood copper (#8B3A0F),
--          scarab teal (#1D6A6A), papyrus cream (#E8DEC5)
-- Font: Merriweather-style serif via GothamBold (closest Roblox has)
-- Layout: wide cartouche panel, hieroglyphic dividers, eye motif toggle

local screenGui = Instance.new("ScreenGui")
screenGui.Name         = "AncientsHUD_Egyptian"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = LocalPlayer.PlayerGui

-- ── MASTER PANEL ──────────────────────────────────────────────────
local panel = Instance.new("Frame")
panel.Name               = "EgyptPanel"
panel.Size               = UDim2.new(0, 520, 0, 170)
panel.Position           = UDim2.new(0.5, -260, 1, -185)
panel.BackgroundColor3   = Color3.fromRGB(10, 6, 20)
panel.BackgroundTransparency = 0.10
panel.BorderSizePixel    = 0
panel.Parent             = screenGui

local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 4)
panelCorner.Parent = panel

-- Outer gold border stroke
local outerStroke = Instance.new("UIStroke")
outerStroke.Color     = Color3.fromRGB(201, 168, 76)
outerStroke.Thickness = 2.5
outerStroke.Transparency = 0
outerStroke.Parent = panel

-- ── INNER BORDER (double-line cartouche effect) ────────────────
local innerBorder = Instance.new("Frame")
innerBorder.Size             = UDim2.new(1, -10, 1, -10)
innerBorder.Position         = UDim2.new(0, 5, 0, 5)
innerBorder.BackgroundTransparency = 1
innerBorder.BorderSizePixel  = 0
innerBorder.Parent           = panel

local innerStroke = Instance.new("UIStroke")
innerStroke.Color     = Color3.fromRGB(139, 58, 15)
innerStroke.Thickness = 1
innerStroke.Transparency = 0.2
innerStroke.Parent = innerBorder

-- ── TITLE BAR ────────────────────────────────────────────────────
local titleBar = Instance.new("Frame")
titleBar.Size               = UDim2.new(1, 0, 0, 30)
titleBar.Position           = UDim2.new(0, 0, 0, 0)
titleBar.BackgroundColor3   = Color3.fromRGB(201, 168, 76)
titleBar.BackgroundTransparency = 0.05
titleBar.BorderSizePixel    = 0
titleBar.Parent             = panel

local titleCorner = Instance.new("UICorner")
titleCorner.CornerRadius = UDim.new(0, 4)
titleCorner.Parent = titleBar

-- Crop bottom corners of title bar
local titleCornerFix = Instance.new("Frame")
titleCornerFix.Size             = UDim2.new(1, 0, 0, 8)
titleCornerFix.Position         = UDim2.new(0, 0, 1, -8)
titleCornerFix.BackgroundColor3 = Color3.fromRGB(201, 168, 76)
titleCornerFix.BackgroundTransparency = 0.05
titleCornerFix.BorderSizePixel  = 0
titleCornerFix.Parent           = titleBar

-- Hieroglyph decoration left
local hieroDeco1 = Instance.new("TextLabel")
hieroDeco1.Size              = UDim2.new(0, 120, 1, 0)
hieroDeco1.Position          = UDim2.new(0, 4, 0, 0)
hieroDeco1.BackgroundTransparency = 1
hieroDeco1.Text              = "𓂀 𓃭 𓆣 𓇿"
hieroDeco1.TextColor3        = Color3.fromRGB(10, 6, 20)
hieroDeco1.TextSize          = 11
hieroDeco1.Font               = Enum.Font.GothamBold
hieroDeco1.TextXAlignment    = Enum.TextXAlignment.Left
hieroDeco1.Parent            = titleBar

local hieroDeco2 = Instance.new("TextLabel")
hieroDeco2.Size              = UDim2.new(0, 120, 1, 0)
hieroDeco2.Position          = UDim2.new(1, -124, 0, 0)
hieroDeco2.BackgroundTransparency = 1
hieroDeco2.Text              = "𓇿 𓆣 𓃭 𓂀"
hieroDeco2.TextColor3        = Color3.fromRGB(10, 6, 20)
hieroDeco2.TextSize          = 11
hieroDeco2.Font               = Enum.Font.GothamBold
hieroDeco2.TextXAlignment    = Enum.TextXAlignment.Right
hieroDeco2.Parent            = titleBar

local titleLabel = Instance.new("TextLabel")
titleLabel.Size              = UDim2.new(1, 0, 1, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text              = "⟡  T H E   A N C I E N T S  ⟡"
titleLabel.TextColor3        = Color3.fromRGB(10, 6, 20)
titleLabel.TextSize          = 14
titleLabel.Font               = Enum.Font.GothamBold
titleLabel.TextXAlignment    = Enum.TextXAlignment.Center
titleLabel.Parent            = titleBar

-- ── HORIZONTAL DIVIDER ─────────────────────────────────────────
local divider = Instance.new("Frame")
divider.Size             = UDim2.new(1, -16, 0, 1)
divider.Position         = UDim2.new(0, 8, 0, 34)
divider.BackgroundColor3 = Color3.fromRGB(139, 58, 15)
divider.BackgroundTransparency = 0.3
divider.BorderSizePixel  = 0
divider.Parent           = panel

-- ── ACTIVATION TOGGLE  (Eye of Ra button) ─────────────────────
local toggleBtn = Instance.new("TextButton")
toggleBtn.Name               = "ToggleBtn"
toggleBtn.Size               = UDim2.new(0, 88, 0, 88)
toggleBtn.Position           = UDim2.new(1, -100, 0, 38)
toggleBtn.BackgroundColor3   = Color3.fromRGB(20, 10, 5)
toggleBtn.BackgroundTransparency = 0.15
toggleBtn.BorderSizePixel    = 0
toggleBtn.Text               = ""
toggleBtn.Parent             = panel

local toggleCorner = Instance.new("UICorner")
toggleCorner.CornerRadius = UDim.new(0, 6)
toggleCorner.Parent = toggleBtn

local toggleStroke = Instance.new("UIStroke")
toggleStroke.Color     = Color3.fromRGB(201, 168, 76)
toggleStroke.Thickness = 2
toggleStroke.Parent = toggleBtn

-- Eye icon
local eyeLabel = Instance.new("TextLabel")
eyeLabel.Size              = UDim2.new(1, 0, 0, 44)
eyeLabel.Position          = UDim2.new(0, 0, 0, 8)
eyeLabel.BackgroundTransparency = 1
eyeLabel.Text              = "𓂀"
eyeLabel.TextColor3        = Color3.fromRGB(245, 208, 107)
eyeLabel.TextSize           = 36
eyeLabel.Font               = Enum.Font.GothamBold
eyeLabel.TextXAlignment    = Enum.TextXAlignment.Center
eyeLabel.Parent            = toggleBtn

local toggleStatusLabel = Instance.new("TextLabel")
toggleStatusLabel.Size              = UDim2.new(1, 0, 0, 18)
toggleStatusLabel.Position          = UDim2.new(0, 0, 1, -24)
toggleStatusLabel.BackgroundTransparency = 1
toggleStatusLabel.Text              = "[ ACTIVE ]"
toggleStatusLabel.TextColor3        = Color3.fromRGB(100, 220, 100)
toggleStatusLabel.TextSize          = 9
toggleStatusLabel.Font               = Enum.Font.GothamBold
toggleStatusLabel.TextXAlignment    = Enum.TextXAlignment.Center
toggleStatusLabel.Parent            = toggleBtn

local toggleSubLabel = Instance.new("TextLabel")
toggleSubLabel.Size              = UDim2.new(1, 0, 0, 12)
toggleSubLabel.Position          = UDim2.new(0, 0, 0, 52)
toggleSubLabel.BackgroundTransparency = 1
toggleSubLabel.Text              = "EYE OF RA"
toggleSubLabel.TextColor3        = Color3.fromRGB(201, 168, 76)
toggleSubLabel.TextSize          = 7
toggleSubLabel.Font               = Enum.Font.GothamBold
toggleSubLabel.TextXAlignment    = Enum.TextXAlignment.Center
toggleSubLabel.Parent            = toggleBtn

-- ── ABILITY SLOT AREA ─────────────────────────────────────────
local slotHolder = Instance.new("Frame")
slotHolder.Size              = UDim2.new(0, 400, 0, 120)
slotHolder.Position          = UDim2.new(0, 6, 0, 38)
slotHolder.BackgroundTransparency = 1
slotHolder.Parent            = panel

local layout = Instance.new("UIListLayout")
layout.FillDirection    = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
layout.VerticalAlignment   = Enum.VerticalAlignment.Center
layout.Padding          = UDim.new(0, 6)
layout.Parent           = slotHolder

-- Ability definitions
local abilities = {
    { key = "LMB", name = "Khopesh\nSlash",  icon = "𓌀",  color = Color3.fromRGB(180, 140, 255), state = State.ATTACK,      sub = "MELEE" },
    { key = "G",   name = "Beam\nVolley",    icon = "𓇻",  color = Color3.fromRGB(245, 208, 107), state = State.RANGE_BEAM,  sub = "RANGED" },
    { key = "V",   name = "Sacred\nBeam",    icon = "𓂋",  color = Color3.fromRGB(100, 210, 255), state = State.SINGLE_BEAM, sub = "BURST" },
    { key = "B",   name = "Ra's\nFireball",  icon = "𓆎",  color = Color3.fromRGB(255, 120, 30),  state = State.FIREBALL,    sub = "FIRE" },
    { key = "P",   name = "Force\nUnlock",   icon = "𓋴",  color = Color3.fromRGB(160, 255, 160), state = nil,               sub = "UTIL" },
}

local abilityFrames = {}

for _, ab in ipairs(abilities) do
    local slot = Instance.new("Frame")
    slot.Size                = UDim2.new(0, 72, 0, 110)
    slot.BackgroundColor3    = Color3.fromRGB(16, 9, 28)
    slot.BackgroundTransparency = 0.25
    slot.BorderSizePixel     = 0
    slot.Parent              = slotHolder

    local sc = Instance.new("UICorner")
    sc.CornerRadius = UDim.new(0, 5)
    sc.Parent = slot

    local border = Instance.new("UIStroke")
    border.Color     = ab.color
    border.Thickness = 1.8
    border.Transparency = 0.50
    border.Parent = slot

    -- Top accent bar (colour strip)
    local topAccent = Instance.new("Frame")
    topAccent.Size             = UDim2.new(1, 0, 0, 4)
    topAccent.BackgroundColor3 = ab.color
    topAccent.BackgroundTransparency = 0.3
    topAccent.BorderSizePixel  = 0
    topAccent.Parent           = slot
    local tac = Instance.new("UICorner"); tac.CornerRadius = UDim.new(0,5); tac.Parent = topAccent

    -- Hieroglyph sub-label
    local subLabel = Instance.new("TextLabel")
    subLabel.Size              = UDim2.new(1, 0, 0, 10)
    subLabel.Position          = UDim2.new(0, 0, 0, 5)
    subLabel.BackgroundTransparency = 1
    subLabel.Text              = ab.sub
    subLabel.TextColor3        = ab.color
    subLabel.TextSize          = 7
    subLabel.Font               = Enum.Font.GothamBold
    subLabel.TextXAlignment    = Enum.TextXAlignment.Center
    subLabel.Parent            = slot

    -- Icon
    local icon = Instance.new("TextLabel")
    icon.Size              = UDim2.new(1, 0, 0, 38)
    icon.Position          = UDim2.new(0, 0, 0, 16)
    icon.BackgroundTransparency = 1
    icon.Text              = ab.icon
    icon.TextSize          = 28
    icon.Font               = Enum.Font.GothamBold
    icon.TextColor3        = ab.color
    icon.TextXAlignment    = Enum.TextXAlignment.Center
    icon.Parent            = slot

    -- Ability name
    local nameLabel = Instance.new("TextLabel")
    nameLabel.Size              = UDim2.new(1, -4, 0, 28)
    nameLabel.Position          = UDim2.new(0, 2, 0, 54)
    nameLabel.BackgroundTransparency = 1
    nameLabel.Text              = ab.name
    nameLabel.TextSize          = 8
    nameLabel.Font               = Enum.Font.Gotham
    nameLabel.TextColor3        = Color3.fromRGB(232, 222, 197)
    nameLabel.TextXAlignment    = Enum.TextXAlignment.Center
    nameLabel.TextWrapped       = true
    nameLabel.Parent            = slot

    -- Key badge
    local keyBadge = Instance.new("Frame")
    keyBadge.Size             = UDim2.new(1, -8, 0, 16)
    keyBadge.Position         = UDim2.new(0, 4, 1, -20)
    keyBadge.BackgroundColor3 = ab.color
    keyBadge.BackgroundTransparency = 0.60
    keyBadge.BorderSizePixel  = 0
    keyBadge.Parent           = slot
    local kbc = Instance.new("UICorner"); kbc.CornerRadius = UDim.new(0,3); kbc.Parent = keyBadge

    local keyLabel = Instance.new("TextLabel")
    keyLabel.Size              = UDim2.new(1, 0, 1, 0)
    keyLabel.BackgroundTransparency = 1
    keyLabel.Text              = "[" .. ab.key .. "]"
    keyLabel.TextSize          = 9
    keyLabel.Font               = Enum.Font.GothamBold
    keyLabel.TextColor3        = Color3.fromRGB(255, 255, 255)
    keyLabel.TextXAlignment    = Enum.TextXAlignment.Center
    keyLabel.Parent            = keyBadge

    abilityFrames[ab.state or ab.key] = { slot = slot, border = border, icon = icon, topAccent = topAccent }
end

-- ── BOTTOM HIEROGLYPH BAND ────────────────────────────────────
local bottomBand = Instance.new("TextLabel")
bottomBand.Size              = UDim2.new(0, 400, 0, 14)
bottomBand.Position          = UDim2.new(0, 6, 1, -16)
bottomBand.BackgroundTransparency = 1
bottomBand.Text              = "𓆣 𓇿 𓃭 𓂀 𓋴 𓂋 𓇻 𓌀 𓆎 𓆣 𓇿 𓃭 𓂀"
bottomBand.TextColor3        = Color3.fromRGB(139, 58, 15)
bottomBand.TextSize          = 9
bottomBand.Font               = Enum.Font.GothamBold
bottomBand.TextXAlignment    = Enum.TextXAlignment.Left
bottomBand.Parent            = panel

-- ── GUI ANIMATIONS ────────────────────────────────────────────
local guiPhase = 0

-- Toggle button logic
local function updateToggleVisuals()
    if ANCIENTS_ACTIVE then
        toggleStroke.Color        = Color3.fromRGB(201, 168, 76)
        eyeLabel.TextColor3       = Color3.fromRGB(245, 208, 107)
        toggleStatusLabel.Text    = "[ ACTIVE ]"
        toggleStatusLabel.TextColor3 = Color3.fromRGB(80, 220, 80)
        toggleBtn.BackgroundColor3 = Color3.fromRGB(20, 10, 5)
        panel.BackgroundTransparency = 0.10
    else
        toggleStroke.Color        = Color3.fromRGB(120, 60, 60)
        eyeLabel.TextColor3       = Color3.fromRGB(120, 80, 80)
        toggleStatusLabel.Text    = "[ SEALED ]"
        toggleStatusLabel.TextColor3 = Color3.fromRGB(200, 60, 60)
        toggleBtn.BackgroundColor3 = Color3.fromRGB(30, 5, 5)
        panel.BackgroundTransparency = 0.45
    end
end

toggleBtn.MouseButton1Click:Connect(function()
    ANCIENTS_ACTIVE = not ANCIENTS_ACTIVE
    if not ANCIENTS_ACTIVE then
        -- Force clean shutdown when deactivated
        forceUnlock()
        setIdleVFX(false)
        for _, track in pairs(T) do if track.IsPlaying then track:Stop(FADE_DEFAULT) end end
        stopIdle2()
    else
        enterIdle(true)
    end
    updateToggleVisuals()
end)

updateToggleVisuals()

RunService.Heartbeat:Connect(function(dt)
    guiPhase += dt * 2.5
    local pulse = (math.sin(guiPhase) * 0.5 + 0.5)
    local pulse2 = (math.sin(guiPhase * 1.6 + 1.2) * 0.5 + 0.5)

    -- Shimmer title bar gold
    if ANCIENTS_ACTIVE then
        local r = math.floor(195 + pulse * 20)
        local g = math.floor(160 + pulse * 25)
        local b = math.floor(60 + pulse2 * 20)
        titleBar.BackgroundColor3 = Color3.fromRGB(r, g, b)
        titleCornerFix.BackgroundColor3 = Color3.fromRGB(r, g, b)
    else
        titleBar.BackgroundColor3 = Color3.fromRGB(80, 40, 40)
        titleCornerFix.BackgroundColor3 = Color3.fromRGB(80, 40, 40)
    end

    -- Eye pulse when active
    if ANCIENTS_ACTIVE then
        local ep = math.sin(guiPhase * 3) * 0.5 + 0.5
        eyeLabel.TextColor3 = Color3.fromRGB(
            math.floor(220 + ep * 35),
            math.floor(180 + ep * 28),
            math.floor(50 + ep * 57)
        )
    end

    -- Highlight active ability slot
    for _, ab in ipairs(abilities) do
        local key   = ab.state or ab.key
        local entry = abilityFrames[key]
        if entry then
            local isActive = ANCIENTS_ACTIVE and (currentState == ab.state and lockedState)
            if isActive then
                entry.border.Transparency = 0
                entry.border.Thickness    = 3.0 + pulse * 1.5
                entry.icon.TextColor3     = Color3.new(1, 1, 1)
                entry.slot.BackgroundColor3 = Color3.fromRGB(
                    math.floor(ab.color.R * 255 * 0.28),
                    math.floor(ab.color.G * 255 * 0.28),
                    math.floor(ab.color.B * 255 * 0.28)
                )
                entry.topAccent.BackgroundTransparency = 0.05 + pulse * 0.3
            else
                entry.border.Transparency = 0.55
                entry.border.Thickness    = 1.8
                entry.icon.TextColor3     = ab.color
                entry.slot.BackgroundColor3 = Color3.fromRGB(16, 9, 28)
                entry.topAccent.BackgroundTransparency = 0.55
            end
        end
    end
end)

-- ================================================================
--  INPUT — LMB=sword  G=beam volley  V=single beam  B=fireball
--          P=force unlock
--  All blocked when ANCIENTS_ACTIVE is false
-- ================================================================
UserInputService.InputBegan:Connect(function(input, gp)
    if gp then return end
    if not ANCIENTS_ACTIVE then return end   -- ← master gate

    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        if lockedState then return end; doSwordAttack()
    elseif input.KeyCode == Enum.KeyCode.G then
        if lockedState then return end; doRangeBeam()
    elseif input.KeyCode == Enum.KeyCode.V then
        if lockedState then return end; doSingleBeam()
    elseif input.KeyCode == Enum.KeyCode.B then
        if lockedState then return end; doFireball()
    elseif input.KeyCode == Enum.KeyCode.P then
        forceUnlock(); enterIdle(true)
    end
end)

-- ================================================================
--  RANDOM IDLE SWAPPER
-- ================================================================
local function tickIdle(dt)
    if currentState ~= State.IDLE then idleTimer=0; return end
    idleTimer += dt
    if idleTimer < idleSwapAt then return end
    local next; repeat next=pickRandomIdle() until next~=currentIdleTrack
    if currentIdleTrack==T.idle2 then stopIdle2()
    elseif currentIdleTrack and currentIdleTrack.IsPlaying then currentIdleTrack:Stop(FADE_DEFAULT) end
    currentIdleTrack=next; idleTimer=0; idleSwapAt=math.random(IDLE_MIN,IDLE_MAX)
    if next==T.idle2 then startIdle2(FADE_DEFAULT) else T.idle1:Play(FADE_DEFAULT) end
end

-- ================================================================
--  HEALTH CHANGE → self stagger
-- ================================================================
Humanoid.HealthChanged:Connect(function(newHealth)
    if not ANCIENTS_ACTIVE then lastHealth=newHealth; return end
    if newHealth < lastHealth then lastHealth=newHealth; doStagger()
    else lastHealth=newHealth end
end)

-- ================================================================
--  MAIN HEARTBEAT
-- ================================================================
RunService.Heartbeat:Connect(function(dt)
    if not ANCIENTS_ACTIVE then return end
    if not Character or not Humanoid then return end
    if Humanoid.Health <= 0 then return end
    if lockedState then return end

    local vel   = HumanoidRootPart.AssemblyLinearVelocity
    local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude

    if speed > 0.5 then
        enterWalk()
    else
        enterIdle()
        tickIdle(dt)
    end
end)

-- ================================================================
--  EXTERNAL SCRIPTS
-- ================================================================
local SCRIPTS_TO_LOAD = {
    { Name="Performance", Description="Optimization and smoother gameplay.",
      URL="https://raw.githubusercontent.com/platinww/CrustyMain/refs/heads/main/universal/DropKick.lua" },
}
local ScriptsLoaded=false
local function safePrint(msg) print("[CaptainTrotter Loader] "..msg) end
local function safeWarn(msg)  warn("[CaptainTrotter Loader] "..msg)  end
local function loadScript(info)
    if not info.URL or info.URL=="" then safeWarn("'"..info.Name.."' has no valid URL."); return end
    safePrint("Loading '"..info.Name.."'...")
    local ok,res=pcall(function() return game:HttpGet(info.URL) end)
    if not ok then safeWarn("Failed to fetch '"..info.Name.."': "..tostring(res)); return end
    if typeof(res)~="string" or res=="" then safeWarn("'"..info.Name.."' returned empty source."); return end
    local fn,err=loadstring(res)
    if not fn then safeWarn("Compile error in '"..info.Name.."': "..tostring(err)); return end
    local ok2,err2=pcall(fn)
    if not ok2 then safeWarn("Runtime error in '"..info.Name.."': "..tostring(err2)); return end
    safePrint("Loaded '"..info.Name.."'.")
end
local function loadExternalScripts()
    if ScriptsLoaded then safeWarn("Scripts already loaded."); return end
    ScriptsLoaded=true; safePrint("Starting external script loader...")
    for _,info in ipairs(SCRIPTS_TO_LOAD) do task.spawn(loadScript,info) end
end
loadExternalScripts()

-- ================================================================
--  RESPAWN SUPPORT
-- ================================================================
local function recreateParticles()
    if leftParticles  then for _,p in pairs(leftParticles)  do if typeof(p)=="Instance" and p.Parent then p:Destroy() end end end
    if rightParticles then for _,p in pairs(rightParticles) do if typeof(p)=="Instance" and p.Parent then p:Destroy() end end end
    local lh=Character:FindFirstChild("LeftHand")  or Character:FindFirstChild("Left Arm")
    local rh=Character:FindFirstChild("RightHand") or Character:FindFirstChild("Right Arm")

    local function mkp(parent)
        local att=Instance.new("Attachment"); att.Position=Vector3.new(0,0,0); att.Parent=parent
        local glow=Instance.new("ParticleEmitter"); glow.Name="AncientGlow"; glow.Parent=att
        glow.Texture="rbxassetid://6101261905"
        glow.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,230,80)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,255,130)),ColorSequenceKeypoint.new(1,Color3.fromRGB(180,130,30))})
        glow.LightEmission=1.0; glow.Lifetime=NumberRange.new(0.5,2.2); glow.Rate=85
        glow.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.10,0.55),NumberSequenceKeypoint.new(0.40,0.80),NumberSequenceKeypoint.new(1,0)})
        glow.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.90),NumberSequenceKeypoint.new(0.08,0.05),NumberSequenceKeypoint.new(0.50,0.35),NumberSequenceKeypoint.new(1,1)})
        glow.Speed=NumberRange.new(0.3,3.0); glow.SpreadAngle=Vector2.new(90,90); glow.EmissionDirection=Enum.NormalId.Top
        glow.RotSpeed=NumberRange.new(-90,90); glow.Acceleration=Vector3.new(0,3.5,0); glow.Enabled=false

        local sparks=Instance.new("ParticleEmitter"); sparks.Name="AncientSparks"; sparks.Parent=att
        sparks.Texture="rbxassetid://6101261905"
        sparks.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,220)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(240,140,5)),ColorSequenceKeypoint.new(1,Color3.fromRGB(80,30,0))})
        sparks.LightEmission=1; sparks.Lifetime=NumberRange.new(0.10,0.80); sparks.Rate=55
        sparks.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.05,0.18),NumberSequenceKeypoint.new(1,0)})
        sparks.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.40),NumberSequenceKeypoint.new(0.25,0.00),NumberSequenceKeypoint.new(1,1)})
        sparks.Speed=NumberRange.new(3,10); sparks.SpreadAngle=Vector2.new(160,160); sparks.RotSpeed=NumberRange.new(-200,200)
        sparks.Acceleration=Vector3.new(0,5,0); sparks.Enabled=false

        local wisps=Instance.new("ParticleEmitter"); wisps.Name="AncientWisps"; wisps.Parent=att
        wisps.Texture="rbxassetid://6101261905"
        wisps.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,240)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,230,120)),ColorSequenceKeypoint.new(1,Color3.fromRGB(160,100,20))})
        wisps.LightEmission=0.90; wisps.Lifetime=NumberRange.new(1.5,4.0); wisps.Rate=18
        wisps.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.20,0.65),NumberSequenceKeypoint.new(1,0)})
        wisps.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.15,0.20),NumberSequenceKeypoint.new(1,1)})
        wisps.Speed=NumberRange.new(0.1,1.2); wisps.SpreadAngle=Vector2.new(50,50); wisps.EmissionDirection=Enum.NormalId.Top
        wisps.RotSpeed=NumberRange.new(-45,45); wisps.Acceleration=Vector3.new(0,1.5,0); wisps.Enabled=false

        local core=Instance.new("ParticleEmitter"); core.Name="AncientCore"; core.Parent=att
        core.Texture="rbxassetid://6101261905"
        core.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,255,255)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,250,180)),ColorSequenceKeypoint.new(1,Color3.fromRGB(255,200,10))})
        core.LightEmission=1.0; core.Lifetime=NumberRange.new(0.06,0.20); core.Rate=120
        core.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0.30),NumberSequenceKeypoint.new(0.50,0.20),NumberSequenceKeypoint.new(1,0)})
        core.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.00),NumberSequenceKeypoint.new(0.60,0.50),NumberSequenceKeypoint.new(1,1)})
        core.Speed=NumberRange.new(0,0.5); core.SpreadAngle=Vector2.new(180,180); core.Enabled=false

        local ring=Instance.new("ParticleEmitter"); ring.Name="AncientRing"; ring.Parent=att
        ring.Texture="rbxassetid://6101261905"
        ring.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(255,240,100)),ColorSequenceKeypoint.new(0.5,Color3.fromRGB(255,165,0)),ColorSequenceKeypoint.new(1,Color3.fromRGB(200,80,0))})
        ring.LightEmission=0.95; ring.Lifetime=NumberRange.new(0.25,0.75); ring.Rate=30
        ring.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.12,0.70),NumberSequenceKeypoint.new(1,0)})
        ring.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,0.70),NumberSequenceKeypoint.new(0.10,0.00),NumberSequenceKeypoint.new(1,1)})
        ring.Speed=NumberRange.new(4,12); ring.SpreadAngle=Vector2.new(360,360); ring.RotSpeed=NumberRange.new(-300,300); ring.Enabled=false

        local light=Instance.new("PointLight"); light.Color=Color3.fromRGB(255,210,60); light.Brightness=0; light.Range=14; light.Parent=att
        return {glow=glow,sparks=sparks,wisps=wisps,core=core,ring=ring,light=light}
    end
    leftParticles=lh and mkp(lh) or nil; rightParticles=rh and mkp(rh) or nil
end

local function fullCharacterSetup(newCharacter)
    if not newCharacter then return end
    Character=newCharacter; Humanoid=Character:WaitForChild("Humanoid"); HumanoidRootPart=Character:WaitForChild("HumanoidRootPart")
    local Anim=Character:FindFirstChild("Animate"); if Anim then Anim.Enabled=false end
    Animator=Humanoid:WaitForChild("Animator")
    for _,track in ipairs(Animator:GetPlayingAnimationTracks()) do track:Stop(0) end

    local function lA(id,looped,priority)
        local anim=Instance.new("Animation"); anim.AnimationId=id
        local track=Animator:LoadAnimation(anim); anim:Destroy()
        track.Looped=looped; track.Priority=priority; return track
    end
    T = {
        idle1=lA(IDS.Idle1,true,Enum.AnimationPriority.Idle), idle2=lA(IDS.Idle2,false,Enum.AnimationPriority.Idle),
        walk=lA(IDS.Walk,true,Enum.AnimationPriority.Movement), preAttack=lA(IDS.PreAttack,false,Enum.AnimationPriority.Action),
        attack=lA(IDS.Attack,false,Enum.AnimationPriority.Action), rangeBeam=lA(IDS.RangeBeam,true,Enum.AnimationPriority.Action4),
    }

    recreateParticles()

    local Hd=Character:WaitForChild("Head")
    if beamSpawnAtt then beamSpawnAtt:Destroy() end
    beamSpawnAtt=Instance.new("Attachment"); beamSpawnAtt.Position=Vector3.new(0,0.5,-0.7); beamSpawnAtt.Parent=Hd
    beamRayParams.FilterDescendantsInstances={Character}

    originalWalkSpeed=Humanoid.WalkSpeed; originalJumpPower=Humanoid.JumpPower
    lastHealth=Humanoid.Health; isBeaming=false; lockedState=false
    beamHitCooldowns={}; beamSnapCooldowns={}

    Humanoid.HealthChanged:Connect(function(newHealth)
        if not ANCIENTS_ACTIVE then lastHealth=newHealth; return end
        if newHealth < lastHealth then lastHealth=newHealth; doStagger() else lastHealth=newHealth end
    end)

    print("✅ The Ancients v2 - Respawn Complete"); enterIdle(true)
end

LocalPlayer.CharacterAdded:Connect(function(newChar) task.wait(0.8); fullCharacterSetup(newChar) end)

LocalPlayer.CharacterRemoving:Connect(function()
    stopIdle2(); setIdleVFX(false); isBeaming=false; lockedState=false
    for _,track in pairs(T) do if track.IsPlaying then track:Stop(0) end end
end)

if LocalPlayer.Character then task.wait(0.5); fullCharacterSetup(LocalPlayer.Character) end

print("🔄 The Ancients v2 — Full Respawn System Active")
enterIdle(true)

-- ================================================================
--  PUBLIC API
-- ================================================================
return {
    enterIdle       = enterIdle,
    enterWalk       = enterWalk,
    enterAttack     = function() if ANCIENTS_ACTIVE and not lockedState then doSwordAttack() end end,
    enterBeam       = function() if ANCIENTS_ACTIVE and not lockedState then doRangeBeam()   end end,
    enterSingleBeam = function() if ANCIENTS_ACTIVE and not lockedState then doSingleBeam()  end end,
    enterFireball   = function() if ANCIENTS_ACTIVE and not lockedState then doFireball()     end end,
    setActive       = function(v) ANCIENTS_ACTIVE = v; updateToggleVisuals() end,
    isActive        = function() return ANCIENTS_ACTIVE end,
}