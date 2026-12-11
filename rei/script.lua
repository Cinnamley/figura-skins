-- ============================================================================
-- Figura Physics Studio — 1:1 Exported Avatar Script (Rei Voxel Chibi)
-- Compatible with Minecraft Figura Mod 0.1.4+ / 0.1.5 / 0.1.6 (Lua 5.2)
-- Features: Multi-bone Hermite Spring-Chain Physics (NEW/OLD), Emotes (1/3/5),
--           Head Pat & Tail Poke + 11 Reactions, Glasses Accessory, 3D Glow VFX,
--           AFK Sleep & Sit-on-Stairs (Auto + Manual), 3D Christmas Noel Outfit
-- ============================================================================

-- Hide vanilla player body & floating vanilla Steve cape cleanly (our CustomCape fits 1:1 on the back!)
vanilla_model.PLAYER:setVisible(false)
vanilla_model.ARMOR:setVisible(false)
vanilla_model.CAPE:setVisible(false)
vanilla_model.ELYTRA:setVisible(true)

if nameplate and nameplate.ENTITY then
  nameplate.ENTITY:setVisible(false)
end

-- Baked preview configuration (adjustable in-game via Action Wheel!)
local CONFIG = {
  mode = "new",          -- "new" (Hermite Spring) or "old" (Legacy)
  interval = 1,          -- 1, 5, or 10 ticks
  stiffness = 1.00,
  damping = 1.00,
  gravity = 1.00,
  wind = 0.30,
  showTailBow = true,
  accessoryOn = false,
  accGlasses = false,
  christmasOutfit = true, -- Trang phục Giáng Sinh (Noel) 3D kèm vật lý
  footIkEnabled = true,         -- Analytical 2-bone Foot & Knee IK + Terrain Raycasting
  afkSleepEnabled = true,       -- Tự động ngáp & cuộn tròn ngủ khi đứng yên AFK
  restPoseMode = "auto",        -- "auto" | "sit_stair" | "sleep"
  cameraDirector = "off",       -- "off" | "cinematic" | "showcase" (host-only F5 renderer:setCamera*)
  cinematicMode = false,        -- 2.35:1 anamorphic letterbox + atmospheric cinema motes + 5-shot F5 director
  outfitMode = "auto",          -- "auto" (tự đổi đồ khi mặc giáp), "battle", or "casual"
  showArmor = true,             -- Overlay giáp Vanilla khớp trục (bật mặc định, tự ẩn móng/cổ giày tránh xuyên)
  armorMode = "no_helmet",      -- "no_helmet" (ẩn mũ giữ tai & tóc) | "full" (đủ bộ) | "boots" (chỉ đôi giày)
  showElytraCape = true,        -- Bật/tắt Cape & Elytra
  capePreset = 1,               -- 1: Khít vai | 2: Lùi né đuôi | 3: Cao vai | 4: Ẩn Cape
  vfxEnabled = true,
  vfxTrails = true,
  vfxAura = true,
  vfxImpactRings = true,
  vfxPreset = "starlight", -- "glacier" | "starlight" | "sakura"
  vfxParticle = "minecraft:end_rod",
  hudEnabled = true,            -- 3D Status & Cinematic Camera HUD (setParentType("HUD"))
  hudGlow = 0.70,               -- Glow halo on the Status HUD card (0.00 - 1.00)
  envReactions = true,          -- Phản ứng tự động theo thời tiết, lạnh/nóng, tối, đói, yếu máu & nguy hiểm
  hudStatusAlert = false,       -- Ẩn mặc định (bật lại bằng chuột phải Env Reactions)
  patPatCompat = true,          -- Tương thích PatPat mod & Figura petpet/patpat API nhiều người chơi
  terrainFootsteps = true,      -- Hiệu ứng bước chân tinh tế theo địa hình (tuyết, nước, hoa anh đào, bụi chạy)
  cuteSounds = true,            -- Âm thanh Minecraft nhẹ nhàng khi xoa đầu, hắt xì, ăn bánh & ăn mừng
  customFpHands = true,         -- Tay Chibi 3D riêng ở góc nhìn thứ nhất (ẩn hoàn toàn ở góc nhìn thứ 3)
  holsterEnabled = true,        -- Tự động đeo vũ khí / khiên trong hotbar sau lưng & bên hông khi không cầm
  socialUiEnabled = true,       -- Tư thế mở túi đồ/rương, bong bóng đang gõ (...) & biểu cảm theo Chat
  socialLookEnabled = true,     -- Tự liếc nhìn bạn bè gần nhất & chuyển động đảo mắt (Eye Tracking)
  lanternPoseEnabled = true,    -- Tự giơ tay cầm đèn lồng, đuốc, la bàn & bản đồ tự nhiên
}

local RAD2DEG = 180 / math.pi
local DEG2RAD = math.pi / 180
local TAIL_COUNT = 5
local _atan2 = math.atan2 or math.atan

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function lerp(a, b, t)
  return a + (b - a) * t
end

local function wrapAngleRad(a)
  while a > math.pi do a = a - math.pi * 2 end
  while a < -math.pi do a = a + math.pi * 2 end
  return a
end

-- Safe recursive bone lookup so the script never crashes if folders are reorganized
local function findBone(node, targetName)
  if not node then return nil end
  if node.getName and node:getName() == targetName then return node end
  if node.getChildren then
    local children = node:getChildren()
    if children then
      for _, child in ipairs(children) do
        local found = findBone(child, targetName)
        if found then return found end
      end
    end
  end
  return nil
end

-- Cubic Hermite spline interpolation (exact match to figuraPhysics.ts NEW engine!)
local function hermiteInterpolate(p0, v0, p1, v1, t, spanDt)
  local u = clamp(t, 0, 1)
  local u2 = u * u
  local u3 = u2 * u
  local h00 = 2 * u3 - 3 * u2 + 1
  local h10 = u3 - 2 * u2 + u
  local h01 = -2 * u3 + 3 * u2
  local h11 = u3 - u2
  return h00 * p0 + h10 * (v0 * spanDt) + h01 * p1 + h11 * (v1 * spanDt)
end

local function createSpring(initial)
  local v = initial or 0
  return { value = v, velocity = 0, prevSolved = v, prevVel = 0, currSolved = v, currVel = 0 }
end

local function createSpringEuler(p, y, r)
  return {
    pitch = createSpring(p or 0),
    yaw = createSpring(y or 0),
    roll = createSpring(r or 0),
  }
end

-- Sub-stepped semi-implicit Euler spring-damper solver (exact match to web preview!)
local function stepSpring(s, target, stiffness, damping, dt, minLim, maxLim)
  s.prevSolved = s.currSolved
  s.prevVel = s.currVel

  if CONFIG.mode == "old" then
    local alpha = clamp(1 - math.exp(-stiffness * 0.085 * dt), 0, 0.82)
    local nextVal = clamp(s.currSolved + (target - s.currSolved) * alpha, minLim, maxLim)
    s.currVel = dt > 1e-5 and ((nextVal - s.currSolved) / dt) or 0
    s.currSolved = nextVal
    s.value = nextVal
    s.velocity = s.currVel
    return
  end

  local subSteps = math.max(1, math.ceil(dt / (1 / 120)))
  local subDt = dt / subSteps
  local pos = s.currSolved
  local vel = s.currVel

  for _ = 1, subSteps do
    local accel = (target - pos) * stiffness - vel * damping
    vel = clamp(vel + accel * subDt, -28, 28)
    pos = pos + vel * subDt
    if pos < minLim then
      pos = minLim
      if vel < 0 then vel = vel * -0.22 end
    elseif pos > maxLim then
      pos = maxLim
      if vel > 0 then vel = vel * -0.22 end
    end
  end

  s.currSolved = pos
  s.currVel = vel
  s.value = pos
  s.velocity = vel
end

local function sampleSpring(s, alpha, spanDt)
  if type(s) ~= "table" or s.prevSolved == nil then return 0 end
  if CONFIG.mode == "old" then
    return s.currSolved
  end
  return hermiteInterpolate(s.prevSolved, s.prevVel, s.currSolved, s.currVel, alpha, spanDt)
end

local function sampleEuler(e, alpha, spanDt)
  if type(e) ~= "table" then return 0, 0, 0 end
  return sampleSpring(e.pitch, alpha, spanDt),
         sampleSpring(e.yaw, alpha, spanDt),
         sampleSpring(e.roll, alpha, spanDt)
end

local function getPunchSwing(delta)
  if player.isSwingingArm and player:isSwingingArm() then
    local st = (player.getSwingTime and player:getSwingTime()) or 0
    local sd = (player.getSwingDuration and player:getSwingDuration()) or 6
    if sd > 0 then
      local frac = clamp((st + (delta or 0)) / sd, 0, 1)
      return math.sin(frac * math.pi) * 1.15
    end
  end
  return 0
end

local function isNonEmptyItem(stack)
  if not stack then return false end
  local id = stack.id or (stack.getID and stack:getID())
  if id == nil or id == "minecraft:air" or id == "air" or id == "" then return false end
  if stack.getCount then
    local cnt = stack:getCount()
    if cnt ~= nil and cnt <= 0 then return false end
  end
  return true
end

-- Classify held light-source or navigation items for natural offhand/mainhand lantern & compass holding poses
local function classifyUtilityItem(stack)
  if not isNonEmptyItem(stack) then return nil end
  local id = string.lower(stack.id or (stack.getID and stack:getID()) or "")
  if id:find("lantern") or id:find("torch") or id:find("candle") or id:find("glowstone")
    or id:find("shroomlight") or id:find("end_rod") or id:find("froglight") or id:find("jack_o_lantern") then
    return "light"
  end
  if id:find("compass") or id:find("clock") or id:find("filled_map") or id == "minecraft:map" then
    return "nav"
  end
  return nil
end

-- Inspect held main-hand & off-hand weapons/items for natural combat, bow, shield & lantern poses
local function getHeldWeaponPose()
  local hasMain, hasOff = false, false
  local mainAction, offAction = "NONE", "NONE"
  local usingItem, blocking = false, false
  local mainUtil, offUtil = nil, nil
  pcall(function()
    local mainStack = player.getHeldItem and player:getHeldItem(false)
    local offStack = player.getHeldItem and player:getHeldItem(true)
    hasMain = isNonEmptyItem(mainStack)
    hasOff = isNonEmptyItem(offStack)
    if hasMain and mainStack.getUseAction then mainAction = mainStack:getUseAction() or "NONE" end
    if hasOff and offStack.getUseAction then offAction = offStack:getUseAction() or "NONE" end
    if hasMain then mainUtil = classifyUtilityItem(mainStack) end
    if hasOff then offUtil = classifyUtilityItem(offStack) end
    usingItem = player.isUsingItem and player:isUsingItem() or false
    blocking = player.isBlocking and player:isBlocking() or false
  end)
  return hasMain, hasOff, mainAction, offAction, usingItem, blocking, mainUtil, offUtil
end

-- Detect equipped armor slots individually (3=Boots, 4=Leggings, 5=Chestplate/Elytra, 6=Helmet)
local function getEquippedArmorFlags()
  local hasArmor, hasElytra = false, false
  local hasBoots, hasLeggings, hasChestplate, hasHelmet = false, false, false, false
  pcall(function()
    if not player.getItem then return end
    for slot = 3, 6 do
      local st = player:getItem(slot)
      if isNonEmptyItem(st) then
        local sid = st.id or (st.getID and st:getID()) or ""
        if slot == 5 and sid == "minecraft:elytra" then
          hasElytra = true
        else
          hasArmor = true
          if slot == 3 then hasBoots = true
          elseif slot == 4 then hasLeggings = true
          elseif slot == 5 then hasChestplate = true
          elseif slot == 6 then hasHelmet = true
          end
        end
      end
    end
  end)
  return hasArmor, hasElytra, hasBoots, hasLeggings, hasChestplate, hasHelmet
end

-- Custom 3D First-Person Chibi Hands container (bound after model M loads)
local FP = { rightArm = nil, leftArm = nil }

-- Manage vanilla armor (fitted via official Armor Pivots), Elytra, hidden floating vanilla Cape & 1st-person hands
local function applyEquipmentState(context, pivotOk)
  local isFP = (context == "FIRST_PERSON")
  pcall(function()
    vanilla_model.PLAYER:setVisible(false)
    local useCustomFp = isFP and CONFIG.customFpHands and (FP.rightArm ~= nil) and (FP.leftArm ~= nil)
    if isFP then
      vanilla_model.RIGHT_ARM:setVisible(not useCustomFp)
      vanilla_model.LEFT_ARM:setVisible(not useCustomFp)
    else
      vanilla_model.RIGHT_ARM:setVisible(false)
      vanilla_model.LEFT_ARM:setVisible(false)
    end
    if FP.rightArm then FP.rightArm:setVisible(useCustomFp) end
    if FP.leftArm then FP.leftArm:setVisible(useCustomFp) end
    local show = CONFIG.showArmor
    local mode = CONFIG.armorMode or "no_helmet"
    local ok = pivotOk or {}
    local showHel = show and (mode == "full") and (ok.helmet == true)
    local showChs = show and (mode ~= "boots") and (ok.chest == true)
    local showLeg = show and (mode ~= "boots") and (ok.legging == true)
    -- Boots always use our knee-anchored 3D Fitted Chibi Boots (ArmorBootR/L); hide vanilla BOOTS to prevent misaligned/floating Steve boots!
    vanilla_model.ARMOR:setVisible(show and (showHel or showChs or showLeg))
    if vanilla_model.HELMET then vanilla_model.HELMET:setVisible(showHel) end
    if vanilla_model.CHESTPLATE then vanilla_model.CHESTPLATE:setVisible(showChs) end
    if vanilla_model.LEGGINGS then vanilla_model.LEGGINGS:setVisible(showLeg) end
    if vanilla_model.BOOTS then vanilla_model.BOOTS:setVisible(false) end
    if vanilla_model.BOOTS_RIGHT_LEG then vanilla_model.BOOTS_RIGHT_LEG:setVisible(false) end
    if vanilla_model.BOOTS_LEFT_LEG then vanilla_model.BOOTS_LEFT_LEG:setVisible(false) end
    -- Always hide vanilla floating Steve cape; CustomCape renders the player's actual CAPE texture snugly on our back!
    vanilla_model.CAPE:setVisible(false)
    vanilla_model.ELYTRA:setVisible(CONFIG.showElytraCape)
  end)
end

-- Official Figura Glow Part API: EMISSIVE_SOLID / EMISSIVE render type + fullbright setLight(15, 15)
local function applyGlowPart(part, enabled, isTranslucent)
  if not part then return end
  pcall(function()
    if enabled then
      part:setPrimaryRenderType(isTranslucent and "EMISSIVE" or "EMISSIVE_SOLID")
      part:setLight(15, 15)
      if isTranslucent then part:setVisible(true) end
    else
      part:setPrimaryRenderType(isTranslucent and "TRANSLUCENT" or "CUTOUT")
      part:setLight(nil)
      if isTranslucent then part:setVisible(false) end
    end
  end)
end

-- Secondary physics spring chains
local TAIL_REST_NEW = { -0.28, 0.24, 0.34, 0.38, 0.26 }
local TAIL_REST_OLD = { -0.52, -0.10, 0.16, 0.24, 0.14 }

local tailSprings = {}
for i = 1, TAIL_COUNT do
  tailSprings[i] = createSpringEuler(TAIL_REST_NEW[i], 0, 0)
end

local squashSpring = createSpring(1.0)
local bodyPitchSpring = createSpring(0)
local bodyRollSpring = createSpring(0)
local capePitchSpring = createSpring(0.28)
local capeRollSpring = createSpring(0)

local earLBase = createSpringEuler(0.08, -0.08, 0.24)
local earLTip  = createSpringEuler(0.05, 0, 0.08)
local earRBase = createSpringEuler(0.08, 0.08, -0.24)
local earRTip  = createSpringEuler(0.05, 0, -0.08)

local antLBase = createSpringEuler(-0.18, 0.06, 0.26)
local antLTip  = createSpringEuler(-0.22, 0, 0.14)
local antRBase = createSpringEuler(-0.18, -0.06, -0.26)
local antRTip  = createSpringEuler(-0.22, 0, -0.14)

local cheekFluffL = createSpringEuler(0, 0, 0)
local cheekFluffR = createSpringEuler(0, 0, 0)
local bangsFluff  = createSpringEuler(0, 0, 0)
local chestFluff  = createSpringEuler(0, 0, 0)
local ribbonSwag  = createSpringEuler(0, 0, 0)
local skirtHem    = createSpringEuler(0, 0, 0)

-- Apply CustomCape position preset & smooth Hermite spring billowing (clears fluffy tail cleanly!)
local function updateCustomCape(capeBone, alpha, span, hasElytra)
  if not capeBone then return end
  local showCape = CONFIG.showElytraCape and (not hasElytra) and (CONFIG.capePreset ~= 4)
  capeBone:setVisible(showCape)
  if not showCape then return end

  local mul = 1.0
  local ox, oy, oz = 0, 0, 0
  local extraTilt = 0
  if CONFIG.capePreset == 2 then
    -- Lùi sau né đuôi cáo bồng
    oy = 0.4 * mul; oz = 1.9 * mul; extraTilt = 0.16
  elseif CONFIG.capePreset == 3 then
    -- Dáng áo choàng cao vai
    oy = 1.35 * mul; oz = 0.65 * mul; extraTilt = 0.06
  end
  capeBone:setPos(ox, oy, oz)

  local cp = clamp(sampleSpring(capePitchSpring, alpha, span) + extraTilt, 0.14, 1.38)
  local cr = clamp(sampleSpring(capeRollSpring, alpha, span), -0.45, 0.45)
  capeBone:setOffsetRot(-cp * RAD2DEG, 0, -cr * RAD2DEG)
end

-- Runtime kinematics & expressive state
local state = {
  time = 0,
  tickCount = 0,
  ticksSinceSolve = 0,
  lastSpanDt = 0.05,
  prevVel = vec(0, 0, 0),
  accel = vec(0, 0, 0),
  prevBodyYaw = 0,
  yawRate = 0,
  prevHeadWorldYaw = 0,
  prevHeadPitch = 0,
  headYawRate = 0,
  headPitchRate = 0,
  wasGrounded = true,
  jumpLegSide = 1,
  walkPhase = 0,
  walkStrength = 0,
  crouchAmount = 0,
  airBlend = 0,
  blinkTimer = 2.6,
  blinkProgress = 0,
  blinkDoubleQueued = false,
  blinkCycleCount = 0,
  earTwitchTimer = 3.2,
  earTwitchSide = 1,
  earTwitchEnergy = 0,
  earListenTimer = 4.1,
  earListenSide = -1,
  earListenTargetL = 0,
  earListenTargetR = 0,
  earListenYawL = 0,
  earListenYawR = 0,
  breathPhase = 0,
  breathEmitted = false,
  activeEmote = "none",
  renderEmote = "none",
  emoteTime = 0,
  emoteDuration = 0,
  emoteBlend = 0,
  headPatEnergy = 0,
  tailPokeEnergy = 0,
  tailPokeDir = 1,
  earBoopEnergy = 0,
  earBoopSide = 1,
  sneezeTimer = 0,
  sneezeFired = false,
  wetShakeEnergy = 0,
  hurtFlinchEnergy = 0,
  eatTreatEnergy = 0,
  sleepyYawnEnergy = 0,
  shyBlushEnergy = 0,
  victoryCheerEnergy = 0,
  curiousTiltEnergy = 0,
  curiousTiltDir = 1,
  curiousTiltPos = 0,
  idleStillTime = 0,
  elytraBlend = 0,
  elytraBank = 0,
  swimBlend = 0,
  rideBlend = 0,
  crawlBlend = 0,
  sitStairBlend = 0,
  sleepBlend = 0,
  inBedSleep = false,
  afkTimer = 0,
  afkYawned = false,
  stairStillTime = 0,
  wasGliding = false,
  prevSpeed3d = 0,
  elytraBoostCooldown = 0,
  wasUsingAction = "NONE",
  itemUseTicks = 0,
  currVelY = 0,
  horizSpeed = 0,
  forceSolve = false,
  lowHpFactor = 0,
  lastHealth = -1,
  lastXpLevel = -1,
  wasWet = false,
  wetTime = 0,
  wasCrouching = false,
  crouchTapTimer = 0,
  greetCooldown = 0,
  lastSwingTime = 0,
  wasSwinging = false,
  prevWalkSin = 0,
  stepTerrainCd = 0,
  initialized = false,
  -- Automatic Minecraft environment, weather & survival vitals sensing state
  env = {
    cold = 0, rain = 0, storm = 0, heat = 0, dark = 0,
    hungry = 0, danger = 0, lowAir = 0, onFire = 0, critHp = 0,
    hp = 20, maxHp = 20, food = 20, air = 300, maxAir = 300,
    hostileNear = false, rainTime = 0, wasInRain = false,
    breathTimer = 0, freezeSneezeCd = 0, thunderCd = 0,
    isColdBiome = false, isHotBiome = false, isDark = false,
  },
  -- Weapon Holster, Inventory/Chat UI pose, Social Friend Look-At & Eye Saccades state
  holster = {
    backId = "", hipId = "", lastBack = "", lastHip = "",
    backTask = nil, hipTask = nil, appliedBack = "", appliedHip = "",
  },
  social = {
    uiMode = 0, lastScreenMode = -1,
    uiInvBlend = 0, uiChatBlend = 0,
    lookYaw = 0, lookPitch = 0, targetYaw = 0, targetPitch = 0,
    nearFriend = 0, gazeTimer = 0, gazeHold = 3.2, gazeCooldown = 0,
    saccadeX = 0, saccadeY = 0, saccadeTx = 0, saccadeTy = 0, saccadeTimer = 1.6,
    chatEmoteCd = 0,
  },
  -- Previous-tick snapshot for buttery-smooth 60-240 FPS delta interpolation in events.render!
  prev = {
    time = 0, walkPhase = 0, walkStrength = 0, crouchAmount = 0, airBlend = 0,
    emoteTime = 0, emoteBlend = 0, blinkProgress = 0,
    headPat = 0, tailPoke = 0, earBoop = 0, sneezeTimer = 0,
    wetShake = 0, hurtFlinch = 0, eatTreat = 0,
    sleepyYawn = 0, shyBlush = 0, victoryCheer = 0, curiousTilt = 0, curiousTiltPos = 0,
    elytraBlend = 0, elytraBank = 0, swimBlend = 0, rideBlend = 0, crawlBlend = 0,
    sitStairBlend = 0, sleepBlend = 0,
    uiInvBlend = 0, uiChatBlend = 0, socialYaw = 0, socialPitch = 0,
    velY = 0, horizSpeed = 0,
  },
}

-- 1:1 Preview Glow VFX Palettes (Glacier / Starlight / Sakura) + 3D Glow Rig Handles
local VFX_THEMES = {
  glacier = {
    label = "Băng tinh",
    primary = vec(0.455, 0.847, 1.0),
    secondary = vec(0.902, 0.973, 1.0),
    accent = vec(0.231, 0.557, 0.918),
    ring = vec(0.549, 0.894, 1.0),
    ambient = "minecraft:snowflake",
  },
  starlight = {
    label = "Sao vàng",
    primary = vec(1.0, 0.875, 0.333),
    secondary = vec(1.0, 0.973, 0.812),
    accent = vec(1.0, 0.624, 0.220),
    ring = vec(1.0, 0.894, 0.420),
    ambient = "minecraft:end_rod",
  },
  sakura = {
    label = "Hoa anh đào",
    primary = vec(1.0, 0.608, 0.784),
    secondary = vec(1.0, 0.902, 0.949),
    accent = vec(1.0, 0.373, 0.620),
    ring = vec(1.0, 0.702, 0.839),
    ambient = "minecraft:cherry_leaves",
  },
}

-- Detached World-Space 3D Glow VFX Engine (Zero character anchoring — true Minecraft World physics!)
local VFX = {
  CUBE_COUNT = 18,
  STAR_COUNT = 14,
  RING_COUNT = 3,
  lastTheme = nil,
  wasHidden = false,
  rings = {},
  ringCursor = 0,
  cubePool = {},
  cubeCursor = 0,
  starPool = {},
  starCursor = 0,
}

local function playCuteSound(id, vol, pitch)
  if not CONFIG.cuteSounds or not player:isLoaded() then return end
  pcall(function()
    if sounds and sounds.playSound then
      sounds:playSound(id, player:getPos() + vec(0, 1.2, 0), vol or 0.24, pitch or 1.15)
    end
  end)
end

local function spawnGlowParticle(pos, vel, colorVec, scale, lifeTicks, customId)
  if not CONFIG.vfxEnabled then return end
  pcall(function()
    local pid = customId or "minecraft:glow"
    local p = particles:newParticle(pid, pos, vel)
    if p then
      if colorVec and p.setColor then p:setColor(colorVec) end
      if scale and p.setScale then p:setScale(scale) end
      if lifeTicks and p.setLifetime then p:setLifetime(lifeTicks) end
    end
  end)
end

-- Contact-synced, minimal Terrain-Aware Footstep VFX (emits ONLY on actual foot-plant frames or landing!)
function VFX.emitTerrainFootstep(pPos, isLanding, isSprint, inRain, inWater)
  if not CONFIG.terrainFootsteps or not CONFIG.vfxEnabled or not pPos then return end
  pcall(function()
    local bid = ""
    if world and world.getBlockState then
      local bs = world.getBlockState(pPos + vec(0, -0.15, 0))
      if bs then
        bid = string.lower(bs.id or (bs.getID and bs:getID()) or "")
      end
    end
    local footPos = pPos + vec((math.random() - 0.5) * 0.18, 0.05, (math.random() - 0.5) * 0.18)
    local isSnow = bid:find("snow") or bid:find("ice") or bid:find("frost")
    local isPetal = bid:find("cherry") or bid:find("azalea") or bid:find("leaves") or bid:find("moss") or bid:find("flower") or bid:find("petal")
    local isWatery = inWater or inRain or bid:find("water") or bid:find("mud")
    if isSnow then
      local n = isLanding and 4 or 2
      for k = 1, n do
        spawnGlowParticle(footPos + vec((math.random() - 0.5) * 0.16, 0.04, (math.random() - 0.5) * 0.16), vec((math.random() - 0.5) * 0.04, 0.05 + math.random() * 0.04, (math.random() - 0.5) * 0.04), nil, 0.65, 16, "minecraft:snowflake")
      end
    elseif isWatery then
      local n = isLanding and 4 or 2
      for k = 1, n do
        spawnGlowParticle(footPos + vec((math.random() - 0.5) * 0.18, 0.04, (math.random() - 0.5) * 0.18), vec((math.random() - 0.5) * 0.06, 0.09 + math.random() * 0.05, (math.random() - 0.5) * 0.06), nil, 0.72, 12, "minecraft:splash")
      end
    elseif isPetal then
      local n = isLanding and 3 or 1
      for k = 1, n do
        spawnGlowParticle(footPos + vec((math.random() - 0.5) * 0.18, 0.08, (math.random() - 0.5) * 0.18), vec((math.random() - 0.5) * 0.04, 0.05 + math.random() * 0.04, (math.random() - 0.5) * 0.04), nil, 0.68, 22, "minecraft:cherry_leaves")
      end
    elseif isLanding or isSprint then
      local n = isLanding and 3 or 2
      for k = 1, n do
        spawnGlowParticle(footPos + vec((math.random() - 0.5) * 0.2, 0.04, (math.random() - 0.5) * 0.2), vec((math.random() - 0.5) * 0.03, 0.03 + math.random() * 0.02, (math.random() - 0.5) * 0.03), nil, 0.55, 10, "minecraft:poof")
      end
    end
  end)
end

for i = 1, VFX.RING_COUNT do
  VFX.rings[i] = { active = false, shown = false, x = 0, y = 0, z = 0, age = 0, life = 0.52, s0 = 0.28, s1 = 1.45, useSec = false }
end
for i = 1, VFX.CUBE_COUNT do
  VFX.cubePool[i] = { active = false, shown = false, x = 0, y = 0, z = 0, px = 0, py = 0, pz = 0, vx = 0, vy = 0, vz = 0, rx = 0, ry = 0, rz = 0, prx = 0, pry = 0, prz = 0, sx = 0, sy = 0, sz = 0, age = 0, life = 1, scale0 = 1, gravity = 0, drag = 1.5, col = nil }
end
for i = 1, VFX.STAR_COUNT do
  VFX.starPool[i] = { active = false, shown = false, x = 0, y = 0, z = 0, px = 0, py = 0, pz = 0, vx = 0, vy = 0, vz = 0, rx = 0, ry = 0, rz = 0, prx = 0, pry = 0, prz = 0, sx = 0, sy = 0, sz = 0, age = 0, life = 1, scale0 = 1, gravity = 0, drag = 1.5, col = nil }
end

local function getVfxTheme()
  return VFX_THEMES[CONFIG.vfxPreset] or VFX_THEMES.glacier
end

local function pickVfxColor(theme)
  local r = math.random()
  if r < 0.5 then return theme.primary
  elseif r < 0.82 then return theme.secondary
  else return theme.accent end
end

local function getBoneWorldPos(bone, fallbackPos)
  if bone and bone.partToWorldMatrix then
    local ok, pos = pcall(function()
      return bone:partToWorldMatrix():apply()
    end)
    if ok and pos then return pos end
  end
  return fallbackPos
end

-- Spawn a detached 3D glowing voxel cube or cross-star in absolute Minecraft world space!
local function spawnWorldParticle(isStar, pos, vel, life, scale0, gravity, drag, col)
  if not CONFIG.vfxEnabled or not pos then return end
  local pool, idx
  if isStar then
    VFX.starCursor = (VFX.starCursor % VFX.STAR_COUNT) + 1
    pool = VFX.starPool
    idx = VFX.starCursor
  else
    VFX.cubeCursor = (VFX.cubeCursor % VFX.CUBE_COUNT) + 1
    pool = VFX.cubePool
    idx = VFX.cubeCursor
  end
  local p = pool[idx]
  p.active = true
  p.x, p.y, p.z = pos.x, pos.y, pos.z
  p.px, p.py, p.pz = pos.x, pos.y, pos.z
  p.vx, p.vy, p.vz = vel.x, vel.y, vel.z
  p.rx = math.random() * 360
  p.ry = math.random() * 360
  p.rz = math.random() * 360
  p.prx, p.pry, p.prz = p.rx, p.ry, p.rz
  p.sx = (math.random() - 0.5) * 320
  p.sy = (math.random() - 0.5) * 360
  p.sz = (math.random() - 0.5) * 280
  p.age = 0
  p.life = life or 0.85
  p.scale0 = scale0 or 1.0
  p.gravity = gravity or 0
  p.drag = drag or 1.8
  p.col = col or getVfxTheme().primary
end

-- Lock a glowing ground shockwave ring at an exact Minecraft world coordinate (never follows player!)
local function triggerShockwave(worldPos, s0, s1, life, useSec)
  if not (CONFIG.vfxEnabled and CONFIG.vfxImpactRings) or not worldPos then return end
  VFX.ringCursor = (VFX.ringCursor % VFX.RING_COUNT) + 1
  local r = VFX.rings[VFX.ringCursor]
  r.active = true
  r.x = worldPos.x
  r.y = worldPos.y + 0.04
  r.z = worldPos.z
  r.age = 0
  r.life = life or 0.52
  r.s0 = s0 or 0.28
  r.s1 = s1 or 1.45
  r.useSec = useSec or false
end

local function spawnVfxBurst(center, count, customId, radialSpd, upwardSpd, grav)
  if not CONFIG.vfxEnabled or not center then return end
  local theme = getVfxTheme()
  local rSpd = radialSpd or 2.1
  local uSpd = upwardSpd or 1.45
  local gVal = grav or 2.6
  local customPid = (type(customId) == "string") and customId or nil
  local customCol = (customId ~= nil and type(customId) ~= "string") and customId or nil
  for i = 1, count do
    local ang = (i / count) * math.pi * 2 + state.time + math.random() * 0.35
    local spd = rSpd * (0.55 + math.random() * 0.75)
    local vy = uSpd * (0.45 + math.random() * 0.85)
    if customPid == "minecraft:heart" then
      spawnGlowParticle(
        center + vec(math.cos(ang) * 0.26, 0.12 + math.random() * 0.22, math.sin(ang) * 0.26),
        vec(math.cos(ang) * 0.06, 0.09 + math.random() * 0.06, math.sin(ang) * 0.06),
        nil, 0.9, 20, "minecraft:heart"
      )
    else
      local isStar = (i % 2 == 1)
      local pCol = customCol or pickVfxColor(theme)
      spawnWorldParticle(
        isStar,
        center + vec(math.cos(ang) * 0.16, 0.08 + math.random() * 0.18, math.sin(ang) * 0.16),
        vec(math.cos(ang) * spd, vy, math.sin(ang) * spd),
        0.55 + math.random() * 0.55,
        (isStar and 0.85 or 0.95) + math.random() * 0.45,
        gVal,
        2.1,
        pCol
      )
      if i % 3 == 0 then
        spawnGlowParticle(
          center + vec(math.cos(ang) * 0.2, 0.12, math.sin(ang) * 0.2),
          vec(math.cos(ang) * 0.08, 0.08, math.sin(ang) * 0.08),
          pCol, 0.7, 14, customPid or "minecraft:end_rod"
        )
      end
    end
  end
end

-- Step all detached World-Space 3D particles & shockwaves cleanly at 20 TPS
local function stepWorldVfx(dt)
  for i = 1, VFX.RING_COUNT do
    local r = VFX.rings[i]
    if r.active then
      r.age = r.age + dt
      if r.age >= r.life then r.active = false end
    end
  end

  local function stepPool(pool, count)
    for i = 1, count do
      local p = pool[i]
      if p.active then
        p.px, p.py, p.pz = p.x, p.y, p.z
        p.prx, p.pry, p.prz = p.rx, p.ry, p.rz
        p.age = p.age + dt
        if p.age >= p.life then
          p.active = false
        else
          local damp = math.exp(-p.drag * dt)
          p.vx = p.vx * damp
          p.vz = p.vz * damp
          p.vy = (p.vy - p.gravity * dt) * math.exp(-p.drag * 0.45 * dt)
          p.x = p.x + p.vx * dt
          p.y = p.y + p.vy * dt
          p.z = p.z + p.vz * dt
          p.rx = p.rx + p.sx * dt
          p.ry = p.ry + p.sy * dt
          p.rz = p.rz + p.sz * dt
        end
      end
    end
  end
  stepPool(VFX.cubePool, VFX.CUBE_COUNT)
  stepPool(VFX.starPool, VFX.STAR_COUNT)
end

-- Bind & detach all 3D Glow VFX parts into true Minecraft World space (setParentType("World") + EMISSIVE + setLight(15, 15))
local function bindGlowVfxRig(rootM, tailTipBone, antLBone, antRBone, handRBone, handLBone, elytraRBone, elytraLBone)
  VFX.root = findBone(rootM, "VfxRoot")
  VFX.magicCircle = findBone(rootM, "VfxMagicCircle")
  VFX.outerRune = findBone(rootM, "VfxOuterRune")
  VFX.innerRune = findBone(rootM, "VfxInnerRune")
  VFX.pips = {
    findBone(rootM, "VfxRunePip1"),
    findBone(rootM, "VfxRunePip2"),
    findBone(rootM, "VfxRunePip3"),
    findBone(rootM, "VfxRunePip4"),
  }
  VFX.shocks = {
    findBone(rootM, "VfxShockwave1"),
    findBone(rootM, "VfxShockwave2"),
    findBone(rootM, "VfxShockwave3"),
  }
  VFX.cubes = {}
  for i = 1, VFX.CUBE_COUNT do VFX.cubes[i] = findBone(rootM, "VfxCube" .. i) end
  VFX.stars = {}
  for i = 1, VFX.STAR_COUNT do VFX.stars[i] = findBone(rootM, "VfxStar" .. i) end
  VFX.tailTip = tailTipBone
  VFX.antL = antLBone
  VFX.antR = antRBone
  VFX.handR = handRBone
  VFX.handL = handLBone
  VFX.elytraR = elytraRBone
  VFX.elytraL = elytraLBone
  VFX.lastTheme = nil

  local function styleGlow(part, isTranslucent, detachWorld)
    if not part then return end
    pcall(function()
      if detachWorld then part:setParentType("World") end
      part:setPrimaryRenderType(isTranslucent and "EMISSIVE" or "EMISSIVE_SOLID")
      part:setLight(15, 15)
    end)
  end

  pcall(function()
    if VFX.magicCircle then
      VFX.magicCircle:setParentType("World")
      VFX.magicCircle:setVisible(false)
    end
  end)
  styleGlow(VFX.outerRune, true, false)
  styleGlow(VFX.innerRune, true, false)
  for i = 1, 4 do styleGlow(VFX.pips[i], false, false) end
  for i = 1, VFX.RING_COUNT do
    styleGlow(VFX.shocks[i], true, true)
    if VFX.shocks[i] then VFX.shocks[i]:setVisible(false) end
  end
  for i = 1, VFX.CUBE_COUNT do
    styleGlow(VFX.cubes[i], false, true)
    if VFX.cubes[i] then VFX.cubes[i]:setVisible(false) end
  end
  for i = 1, VFX.STAR_COUNT do
    styleGlow(VFX.stars[i], false, true)
    if VFX.stars[i] then VFX.stars[i]:setVisible(false) end
  end
end

local EVENTS
local UI_ACTIONS = { pageNames = {}, wheelTitles = {} }

-- ============================================================================
-- Dedicated Standalone Special Events (on-demand VFX events synced across multiplayer)
-- Drives 3D World VFX, character reactions & HUD Glow (zero fullscreen letterbox!)
-- ============================================================================
EVENTS = {
  activeId = nil,
  age = 0,
  duration = 0,
  mood = nil,
  label = nil,
  env = 0,
  glowBoost = 0,
  jitter = 0,
  specs = {
    frost_burst = {
      label = "Bao Tuyet Frostbite",
      dur = 3.4, mood = "ice", vfx = "frostbite_drop", react = "victory_cheer",
      glowBoost = 0.22, jitter = 0.0,
    },
    scorched_overdrive = {
      label = "Lua Chay Scorched",
      dur = 3.6, mood = "scorched", vfx = "scorched_surge", react = "ear_boop",
      glowBoost = 0.26, jitter = 0.0,
    },
    glitch_pulse = {
      label = "Nhieu Song Glitch",
      dur = 2.4, mood = "dual", vfx = "glitch_step", react = "hurt_flinch",
      glowBoost = 0.26, jitter = 0.25,
    },
    ice_shatter = {
      label = "Vo Bang Snowgrave",
      dur = 3.8, mood = "dual", vfx = "ice_shatter", react = "hurt_flinch",
      glowBoost = 0.30, jitter = 0.2,
    },
    void_calm = {
      label = "Khoang Lang Void",
      dur = 4.5, mood = "void", vfx = "calm_interlude", react = "shy_blush",
      glowBoost = 0.14, jitter = 0.0,
    },
  },
}

function EVENTS.step(dt)
  if not EVENTS.activeId then
    EVENTS.env = 0
    EVENTS.glowBoost = 0
    EVENTS.jitter = 0
    EVENTS.mood = nil
    EVENTS.label = nil
    return
  end
  EVENTS.age = EVENTS.age + dt
  if EVENTS.age >= EVENTS.duration then
    EVENTS.activeId = nil
    EVENTS.age = 0
    EVENTS.duration = 0
    EVENTS.env = 0
    EVENTS.glowBoost = 0
    EVENTS.jitter = 0
    EVENTS.mood = nil
    EVENTS.label = nil
    return
  end
  local sp = EVENTS.specs[EVENTS.activeId]
  if not sp then return end
  local u = clamp(EVENTS.age / math.max(0.1, EVENTS.duration), 0, 1)
  local atk = clamp(u / 0.12, 0, 1)
  local rel = math.max(0, 1 - math.max(0, (u - 0.22) / 0.78)) ^ 1.35
  EVENTS.env = atk * rel
  EVENTS.glowBoost = (sp.glowBoost or 0.24) * EVENTS.env
  EVENTS.jitter = sp.jitter * math.max(0, 1 - u)
  EVENTS.mood = sp.mood
  EVENTS.label = sp.label
end

-- ============================================================================
-- 3D Status & Cinematic Camera HUD (Action Wheel Title Plate, Status Card & Cinema Bars)
-- Single CamUiRoot with explicit ParentType="None" on all Ui* children (zero duplication!)
-- ============================================================================
local HUD = {
  root = nil,
  -- Optional Reactive Vitals & Environment Status HUD (122x44, OFF by default)
  stPanel = nil,
  stGlowRim = nil,
  stBackdrop = nil,
  stFrame = nil,
  stDot = nil,
  hpTrack = nil,
  hpFill = nil,
  foodTrack = nil,
  foodFill = nil,
  envTrack = nil,
  envFill = nil,
  stTextAnchor = nil,
  txtStTitle = nil,
  txtHpLbl = nil,
  txtHp = nil,
  txtFoodLbl = nil,
  txtFood = nil,
  txtEnvLbl = nil,
  txtEnv = nil,
  lastStTheme = nil,
  lastStTitleStr = "",
  lastHpStr = "",
  lastFoodStr = "",
  lastEnvStr = "",
  wheelTitleActive = false,
  lastWheelTitleKey = "",
  camDirectorActive = false,
  cinemaTop = nil,
  cinemaBot = nil,
  cinemaBlend = 0,
  prevCinemaBlend = 0,
  cinemaBarH = 0,
  cinemaMoteTimer = 0,
  wasHidden = true,
  hasCamPrev = false,
  prevCamYaw = 0,
  prevCamPitch = 0,
  swayYaw = 0, prevSwayYaw = 0, swayYawVel = 0,
  swayPitch = 0, prevSwayPitch = 0, swayPitchVel = 0,
  swayX = 0, prevSwayX = 0,
  swayY = 0, prevSwayY = 0,
  actionToggle = nil,
  actionGlow = nil,
  keyToggle = nil,
}

function HUD.bind(rootM)
  HUD.root = findBone(rootM, "CamUiRoot")
  HUD.stPanel = findBone(rootM, "UiStatusPanel")
  HUD.stGlowRim = findBone(rootM, "UiStGlowRim")
  HUD.stBackdrop = findBone(rootM, "UiStBackdrop")
  HUD.stFrame = findBone(rootM, "UiStFrame")
  HUD.stDot = findBone(rootM, "UiStDot")
  HUD.hpTrack = findBone(rootM, "UiHpTrack")
  HUD.hpFill = findBone(rootM, "UiHpFill")
  HUD.foodTrack = findBone(rootM, "UiFoodTrack")
  HUD.foodFill = findBone(rootM, "UiFoodFill")
  HUD.envTrack = findBone(rootM, "UiEnvTrack")
  HUD.envFill = findBone(rootM, "UiEnvFill")
  HUD.stTextAnchor = findBone(rootM, "UiStTextAnchor")
  HUD.cinemaTop = findBone(rootM, "UiCinemaTop")
  HUD.cinemaBot = findBone(rootM, "UiCinemaBot")
  if not HUD.root then return end

  -- Only CamUiRoot gets ParentType="HUD"; every Ui* child explicitly gets ParentType="None" to prevent duplication!
  pcall(function()
    HUD.root:setParentType("HUD")
    HUD.root:setVisible(false)
    HUD.wasHidden = true
    if HUD.stPanel then HUD.stPanel:setParentType("None"); HUD.stPanel:setVisible(false) end
    if HUD.stGlowRim then HUD.stGlowRim:setParentType("None") end
    if HUD.stBackdrop then HUD.stBackdrop:setParentType("None") end
    if HUD.stFrame then HUD.stFrame:setParentType("None") end
    if HUD.stDot then HUD.stDot:setParentType("None") end
    if HUD.hpTrack then HUD.hpTrack:setParentType("None") end
    if HUD.hpFill then HUD.hpFill:setParentType("None") end
    if HUD.foodTrack then HUD.foodTrack:setParentType("None") end
    if HUD.foodFill then HUD.foodFill:setParentType("None") end
    if HUD.envTrack then HUD.envTrack:setParentType("None") end
    if HUD.envFill then HUD.envFill:setParentType("None") end
    if HUD.stTextAnchor then HUD.stTextAnchor:setParentType("None") end
    if HUD.cinemaTop then HUD.cinemaTop:setParentType("None"); HUD.cinemaTop:setVisible(false) end
    if HUD.cinemaBot then HUD.cinemaBot:setParentType("None"); HUD.cinemaBot:setVisible(false) end
  end)

  if not host:isHost() then return end

  local function styleHudPart(part, renderType)
    if not part then return end
    pcall(function()
      part:setPrimaryRenderType(renderType)
      if part.setSecondaryRenderType and renderType ~= "EMISSIVE_SOLID" then
        part:setSecondaryRenderType("NONE")
      end
      part:setLight(15, 15)
    end)
  end

  styleHudPart(HUD.stGlowRim, "TRANSLUCENT")
  styleHudPart(HUD.stBackdrop, "TRANSLUCENT")
  styleHudPart(HUD.stFrame, "CUTOUT")
  styleHudPart(HUD.hpTrack, "CUTOUT")
  styleHudPart(HUD.foodTrack, "CUTOUT")
  styleHudPart(HUD.envTrack, "CUTOUT")
  styleHudPart(HUD.cinemaTop, "EMISSIVE_SOLID")
  styleHudPart(HUD.cinemaBot, "EMISSIVE_SOLID")
  pcall(function()
    if HUD.cinemaTop then HUD.cinemaTop:setColor(0.024, 0.028, 0.039) end
    if HUD.cinemaBot then HUD.cinemaBot:setColor(0.024, 0.028, 0.039) end
    if HUD.stGlowRim then HUD.stGlowRim:setOpacity(0); HUD.stGlowRim:setVisible(false) end
    if HUD.stBackdrop then HUD.stBackdrop:setColor(0.078, 0.082, 0.098); HUD.stBackdrop:setOpacity(0.92) end
    if HUD.stFrame then HUD.stFrame:setColor(0.18, 0.19, 0.23) end
    if HUD.hpTrack then HUD.hpTrack:setColor(0.17, 0.18, 0.22) end
    if HUD.foodTrack then HUD.foodTrack:setColor(0.17, 0.18, 0.22) end
    if HUD.envTrack then HUD.envTrack:setColor(0.17, 0.18, 0.22) end
  end)
  styleHudPart(HUD.stDot, "EMISSIVE_SOLID")
  styleHudPart(HUD.hpFill, "EMISSIVE_SOLID")
  styleHudPart(HUD.foodFill, "EMISSIVE_SOLID")
  styleHudPart(HUD.envFill, "EMISSIVE_SOLID")

  -- Status Card TextTasks (Optional English Vitals & Environment Status — 3 dedicated bar rows)
  if HUD.stTextAnchor and HUD.stTextAnchor.newText then
    pcall(function()
      HUD.txtStTitle = HUD.stTextAnchor:newText("ui_st_title")
      HUD.txtStTitle:setAlignment("LEFT"):setShadow(true):setBackground(false):setScale(0.46):setPos(-6.8, -0.6, -0.2):setLight(15, 15)
      HUD.txtHpLbl = HUD.stTextAnchor:newText("ui_hp_lbl")
      HUD.txtHpLbl:setAlignment("LEFT"):setShadow(true):setBackground(false):setScale(0.38):setPos(0, -11.4, -0.2):setLight(15, 15):setText("HP")
      HUD.txtHp = HUD.stTextAnchor:newText("ui_hp")
      HUD.txtHp:setAlignment("RIGHT"):setShadow(true):setBackground(false):setScale(0.38):setPos(-109, -11.4, -0.2):setLight(15, 15)
      HUD.txtFoodLbl = HUD.stTextAnchor:newText("ui_food_lbl")
      HUD.txtFoodLbl:setAlignment("LEFT"):setShadow(true):setBackground(false):setScale(0.38):setPos(0, -20.8, -0.2):setLight(15, 15):setText("FOOD")
      HUD.txtFood = HUD.stTextAnchor:newText("ui_food")
      HUD.txtFood:setAlignment("RIGHT"):setShadow(true):setBackground(false):setScale(0.38):setPos(-109, -20.8, -0.2):setLight(15, 15)
      HUD.txtEnvLbl = HUD.stTextAnchor:newText("ui_env_lbl")
      HUD.txtEnvLbl:setAlignment("LEFT"):setShadow(true):setBackground(false):setScale(0.38):setPos(0, -30.2, -0.2):setLight(15, 15):setText("ENV")
      HUD.txtEnv = HUD.stTextAnchor:newText("ui_env")
      HUD.txtEnv:setAlignment("RIGHT"):setShadow(true):setBackground(false):setScale(0.38):setPos(-109, -30.2, -0.2):setLight(15, 15)
    end)
  end
end

-- English Priority Vitals & Environment Status Resolver for optional Panel 2
function HUD.resolveStatus()
  local ev = state.env
  local maxHp = math.max(1, ev.maxHp or 20)
  local hp = clamp(ev.hp or maxHp, 0, maxHp)
  local hpRatio = hp / maxHp
  local food = clamp(ev.food or 20, 0, 20)
  local airRatio = clamp((ev.air or 300) / math.max(1, ev.maxAir or 300), 0, 1)

  if ev.onFire > 0.35 then
    return "fire", "ON FIRE! [CRIT]", "FIRE!", 0.96, vec(1.0, 0.30, 0.16), 2
  elseif ev.lowAir > 0.35 then
    return "drown", "DROWNING! [CRIT]", "AIR " .. math.floor(airRatio * 100) .. "%", math.max(0.08, airRatio), vec(0.22, 0.78, 1.0), 2
  elseif hpRatio <= 0.25 and hp > 0 then
    return "crit_hp", "CRITICAL HP! [CRIT]", "INJURED", 0.22, vec(0.98, 0.20, 0.32), 2
  elseif ev.danger > 0.35 then
    return "danger", "DANGER! [HOSTILE]", "MOB NEAR", 0.96, vec(0.95, 0.27, 0.27), 2
  elseif hpRatio <= 0.45 and hp > 0 then
    return "low_hp", "LOW HP! [VITALS]", "INJURED", 0.38, vec(0.96, 0.35, 0.45), 2
  elseif food <= 6 then
    return "starving", "STARVING! [VITALS]", "NO FOOD", 0.20, vec(0.98, 0.52, 0.12), 2
  elseif food <= 10 then
    return "hungry", "HUNGRY [VITALS]", "LOW FOOD", 0.42, vec(0.96, 0.68, 0.16), 1
  elseif ev.storm > 0.35 then
    return "storm", "STORM! [SEVERE]", "GALE", 0.94, vec(0.25, 0.76, 1.0), 2
  elseif ev.rain > 0.35 then
    return "rain", "RAIN [WEATHER]", "WET", 0.74, vec(0.38, 0.65, 0.98), 1
  elseif ev.cold > 0.35 then
    return "cold", "FREEZING [COLD]", "FROST", 0.86, vec(0.42, 0.91, 0.98), 1
  elseif ev.heat > 0.35 then
    return "heat", "HEATWAVE [HOT]", "SCORCH", 0.88, vec(0.98, 0.58, 0.24), 1
  elseif ev.dark > 0.35 then
    return "dark", "DARKNESS [CAVE]", "DARK", 0.72, vec(0.66, 0.55, 0.98), 1
  end
  return "calm", "SAFE [CLEAR]", "CALM", 0.28, vec(0.20, 0.83, 0.60), 0
end

function HUD.toggle()
  CONFIG.hudEnabled = not CONFIG.hudEnabled
  pcall(function()
    if HUD.actionToggle and HUD.actionToggle.setToggled then
      HUD.actionToggle:setToggled(CONFIG.hudEnabled)
    end
  end)
end

function HUD.step(dt)
  if not host:isHost() or not HUD.root or not player:isLoaded() then return end
  HUD.prevSwayYaw = HUD.swayYaw
  HUD.prevSwayPitch = HUD.swayPitch
  HUD.prevSwayX = HUD.swayX
  HUD.prevSwayY = HUD.swayY

  local rot = nil
  pcall(function()
    if client and client.getCameraRot then
      rot = client:getCameraRot()
    end
  end)
  if not rot then rot = player:getRot() end
  local curPitch = (rot and rot.x) or 0
  local curYaw = (rot and rot.y) or 0

  if not HUD.hasCamPrev then
    HUD.prevCamYaw = curYaw
    HUD.prevCamPitch = curPitch
    HUD.hasCamPrev = true
  end
  local dYawDeg = ((curYaw - HUD.prevCamYaw + 180) % 360) - 180
  local dPitchDeg = curPitch - HUD.prevCamPitch
  HUD.prevCamYaw = curYaw
  HUD.prevCamPitch = curPitch

  local yawVelRad = clamp((dYawDeg * DEG2RAD) / math.max(0.01, dt), -6, 6)
  local pitchVelRad = clamp((dPitchDeg * DEG2RAD) / math.max(0.01, dt), -6, 6)

  -- Smooth spring-damper HUD inertia (k=96, d=13.5)
  local targetYaw = clamp(-yawVelRad * 2.8, -7.5, 7.5)
  local targetPitch = clamp(pitchVelRad * 2.2, -5.0, 5.0)
  local k, d = 96, 13.5
  HUD.swayYawVel = HUD.swayYawVel + ((targetYaw - HUD.swayYaw) * k - HUD.swayYawVel * d) * dt
  HUD.swayYaw = HUD.swayYaw + HUD.swayYawVel * dt
  HUD.swayPitchVel = HUD.swayPitchVel + ((targetPitch - HUD.swayPitch) * k - HUD.swayPitchVel * d) * dt
  HUD.swayPitch = HUD.swayPitch + HUD.swayPitchVel * dt

  local posAlpha = 1 - math.exp(-10 * dt)
  HUD.swayX = HUD.swayX + (clamp(-yawVelRad * 4.0, -9, 9) - HUD.swayX) * posAlpha
  HUD.swayY = HUD.swayY + (clamp(pitchVelRad * 3.2, -7, 7) - HUD.swayY) * posAlpha

  -- Smoothly ease 2.35:1 Cinematic Letterbox bars + gentle drifting atmospheric light motes
  HUD.prevCinemaBlend = HUD.cinemaBlend
  local cTarget = CONFIG.cinematicMode and 1 or 0
  HUD.cinemaBlend = HUD.cinemaBlend + (cTarget - HUD.cinemaBlend) * (1 - math.exp(-7.5 * dt))
  if CONFIG.cinematicMode and particles and player:isLoaded() then
    HUD.cinemaMoteTimer = HUD.cinemaMoteTimer + dt
    if HUD.cinemaMoteTimer >= 0.36 then
      HUD.cinemaMoteTimer = 0
      pcall(function()
        local p = player:getPos()
        local ang = math.random() * 6.283
        local rad = 1.4 + math.random() * 2.8
        local py = p.y + 0.5 + math.random() * 2.4
        local mp = particles:newParticle("minecraft:end_rod", p.x + math.cos(ang) * rad, py, p.z + math.sin(ang) * rad, (math.random() - 0.5) * 0.015, 0.014, (math.random() - 0.5) * 0.015)
        if mp and mp.setScale then mp:setScale(0.45) end
        if mp and mp.setLifetime then mp:setLifetime(26) end
      end)
    end
  end
end

-- Always-visible Action Wheel Title Plate (shows Page + Hovered Slot Title even if Figura client hides wheel labels!)
function HUD.renderWheelTitle()
  if not host:isHost() then return false end
  local okOpen, wheelOpen = pcall(function()
    return action_wheel and action_wheel.isEnabled and action_wheel:isEnabled()
  end)
  if not (okOpen and wheelOpen) then
    if HUD.wheelTitleActive then
      HUD.wheelTitleActive = false
      HUD.lastWheelTitleKey = ""
      pcall(function()
        if host.setActionbar then host:setActionbar("") end
      end)
    end
    return false
  end

  local pageName = "Action Wheel"
  local actTitle = "Rê chuột vào ô để xem tên mục"
  local stateTag = ""
  pcall(function()
    local curPage = action_wheel.getCurrentPage and action_wheel:getCurrentPage() or nil
    if curPage then
      pageName = UI_ACTIONS.pageNames[curPage]
        or (curPage.getTitle and curPage:getTitle())
        or pageName
    end
    local selAct = action_wheel.getSelectedAction and action_wheel:getSelectedAction() or nil
    if selAct then
      local isTog = selAct.isToggled and selAct:isToggled() or false
      local meta = UI_ACTIONS.wheelTitles[selAct]
      local rawTitle = nil
      if isTog and selAct.getToggleTitle then
        rawTitle = selAct:getToggleTitle()
      end
      if (not rawTitle or rawTitle == "") and selAct.getTitle then
        rawTitle = selAct:getTitle()
      end
      if rawTitle and rawTitle ~= "" then
        actTitle = rawTitle
      elseif meta then
        actTitle = (isTog and meta.on) or meta.off or actTitle
      end
      if meta and meta.on then
        stateTag = isTog and " [BẬT]" or " [TẮT]"
      end
    end
  end)

  local key = pageName .. "|" .. actTitle .. "|" .. stateTag
  HUD.wheelTitleActive = true
  if key ~= HUD.lastWheelTitleKey then
    HUD.lastWheelTitleKey = key
    pcall(function()
      if host.setActionbar then
        local banner = toJson and toJson({
          "",
          { text = "[ " .. string.upper(pageName) .. " ]", color = "#F0B429", bold = true },
          { text = "  ▸  ", color = "#7DE5FF" },
          { text = actTitle, color = "#F4F4F5", bold = true },
          (stateTag ~= "" and { text = stateTag, color = (stateTag == " [BẬT]") and "#34D399" or "#A1A1AA", bold = true } or ""),
        }) or ("[" .. pageName .. "] " .. actTitle .. stateTag)
        host:setActionbar(banner)
      end
    end)
  end
  return true
end

function HUD.render(delta)
  if not host:isHost() then return end
  -- Always render Action Wheel Title Plate when player holds B, even if 3D HUD is turned off!
  HUD.renderWheelTitle()
  if not HUD.root then return end
  if not CONFIG.hudEnabled then
    if not HUD.wasHidden then
      HUD.root:setVisible(false)
      HUD.wasHidden = true
    end
    return
  end
  if HUD.wasHidden then
    HUD.root:setVisible(true)
    HUD.wasHidden = false
  end

  local t = state.time + delta * 0.05
  local sy = lerp(HUD.prevSwayYaw, HUD.swayYaw, delta)
  local sp = lerp(HUD.prevSwayPitch, HUD.swayPitch, delta)
  local sx = lerp(HUD.prevSwayX, HUD.swayX, delta)
  local syPos = lerp(HUD.prevSwayY, HUD.swayY, delta)

  local hudScale = 0.88
  local winW, winH = 540, 300
  pcall(function()
    if client and client.getScaledWindowSize then
      local win = client:getScaledWindowSize()
      if win and win.x and win.y and win.y > 0 then
        winW = win.x
        winH = win.y
        hudScale = clamp(win.x / 620, 0.80, 1.15)
      end
    end
  end)

  local cBlend = lerp(HUD.prevCinemaBlend, HUD.cinemaBlend, delta)
  local barH = clamp(winH * 0.068, 12, 26) * cBlend
  HUD.cinemaBarH = barH

  local jx = (EVENTS.jitter > 0.01) and (math.sin(t * 68) * 1.8 * EVENTS.jitter) or 0
  local jy = (EVENTS.jitter > 0.01) and (math.cos(t * 53) * 1.2 * EVENTS.jitter) or 0
  -- Figura HUD: -X = right, -Y = down, -Z = closer (steady top-left anchor cleanly below top cinema matte bar!)
  local rootPosX = -10 - sx - jx
  local rootPosY = -(10 + barH) - syPos - jy
  HUD.root:setPos(rootPosX, rootPosY, -240)
  HUD.root:setScale(hudScale, hudScale, hudScale)

  -- 2.35:1 Anamorphic Widescreen Letterbox Bars (smoothly framed at top & bottom edges of viewport)
  local showCinemaBars = (cBlend > 0.01)
  if HUD.cinemaTop then
    HUD.cinemaTop:setVisible(showCinemaBars)
    if showCinemaBars then
      HUD.cinemaTop:setPos((0 - rootPosX) / hudScale, (0 - rootPosY) / hudScale, 4)
      HUD.cinemaTop:setScale((winW + 4) / hudScale, math.max(0.5, barH) / hudScale, 1)
    end
  end
  if HUD.cinemaBot then
    HUD.cinemaBot:setVisible(showCinemaBars)
    if showCinemaBars then
      HUD.cinemaBot:setPos((0 - rootPosX) / hudScale, (-winH - rootPosY) / hudScale, 4)
      HUD.cinemaBot:setScale((winW + 4) / hudScale, math.max(0.5, barH) / hudScale, 1)
    end
  end

  local glowMul = clamp(CONFIG.hudGlow or 0, 0, 1)

  -- -------------------------------------------------------------------------
  -- PANEL 2: Optional Reactive Vitals & Environment Status HUD (OFF by default -> 1:1 Web HUD)
  -- -------------------------------------------------------------------------
  if HUD.stPanel then
    HUD.stPanel:setVisible(CONFIG.hudStatusAlert)
  end
  if CONFIG.hudStatusAlert and HUD.stPanel then
    local stKey, stTitleStr, envTag, envFill, stCol, stUrg = HUD.resolveStatus()
    local ev = state.env
    local maxHp = math.max(1, ev.maxHp or 20)
    local hp = clamp(ev.hp or maxHp, 0, maxHp)
    local hpRatio = clamp(hp / maxHp, 0.04, 1.0)
    local food = clamp(ev.food or 20, 0, 20)
    local foodRatio = clamp(food / 20, 0.04, 1.0)

    -- Distinct per-state Status Card 3D Animations
    local stOffX, stOffY = 0, 0
    local stRotX, stRotY, stRotZ = 0, 0, 0
    local stSc = 1.0
    local stPulse = 0.25 + 0.25 * math.sin(t * 1.8)
    local dotSpin = t * 28

    if stKey == "low_hp" or stKey == "crit_hp" then
      local cyc = (t * (stKey == "crit_hp" and 1.85 or 1.45)) % 1.0
      local lub = math.exp(-math.pow((cyc - 0.12) / 0.055, 2))
      local dub = math.exp(-math.pow((cyc - 0.30) / 0.065, 2)) * 0.72
      local hb = math.max(lub, dub)
      stSc = 1.0 + hb * (stKey == "crit_hp" and 0.042 or 0.028)
      stRotX = hb * 1.4
      stOffY = hb * 0.65
      stPulse = hb
      dotSpin = t * 50
    elseif stKey == "danger" or stKey == "drown" then
      local strobe = math.pow(0.5 + 0.5 * math.sin(t * 11.5), 2)
      stOffX = math.sin(t * 48) * 1.0
      stOffY = math.cos(t * 40) * 0.7
      stRotZ = math.sin(t * 36) * 1.8
      stSc = 1.0 + strobe * 0.02
      stPulse = strobe
      dotSpin = t * 185
    elseif stKey == "fire" then
      local blaze = 0.5 + 0.5 * math.sin(t * 16.0)
      stOffX = math.sin(t * 42) * 0.75
      stOffY = math.sin(t * 11.5) * 1.1
      stRotX = math.sin(t * 9.5) * 1.8
      stRotZ = math.cos(t * 13.0) * 1.4
      stSc = 1.0 + blaze * 0.024
      stPulse = blaze
      dotSpin = t * 160
    elseif stKey == "hungry" or stKey == "starving" then
      local rumble = math.pow(math.max(0, math.sin(t * 2.4)), 4)
      stOffY = -rumble * (stKey == "starving" and 1.8 or 1.2) + math.sin(t * 18) * rumble * 0.28
      stRotX = -rumble * 2.6
      stRotZ = math.sin(t * 14) * rumble * 1.2
      stPulse = 0.35 + rumble * 0.65
      dotSpin = t * 44
    elseif stKey == "cold" then
      local burst = math.pow(math.max(0, math.sin(t * 1.95)), 2)
      stOffX = math.sin(t * 58) * 0.95 * burst
      stRotZ = math.sin(t * 52) * 1.15 * burst
      stPulse = 0.3 + burst * 0.7
      dotSpin = t * 60
    elseif stKey == "storm" then
      local gust = math.sin(t * 2.5) * 0.65 + math.sin(t * 6.3) * 0.35
      local bolt = (math.sin(t * 9.4) > 0.92) and 1.0 or 0.0
      stOffX = gust * 1.3
      stRotY = gust * 2.8
      stRotZ = gust * 2.0
      stSc = 1.0 + bolt * 0.028
      stPulse = math.max(0.35 + 0.35 * math.abs(gust), bolt)
      dotSpin = t * 140
    elseif stKey == "rain" then
      local drop = math.abs(math.sin(t * 4.4))
      stOffY = -drop * 0.9
      stRotZ = -0.8 + math.sin(t * 2.1) * 0.65
      stPulse = 0.35 + drop * 0.45
      dotSpin = t * 42
    elseif stKey == "heat" then
      local wave = math.sin(t * 3.2)
      stOffY = wave * 0.95
      stRotX = math.cos(t * 2.6) * 1.5
      stRotY = math.sin(t * 1.9) * 1.4
      stPulse = 0.45 + 0.45 * math.sin(t * 4.2)
      dotSpin = t * 55
    elseif stKey == "dark" then
      local scan = math.sin(t * 1.35)
      stRotY = scan * 3.6
      stRotZ = scan * 0.8
      stOffY = math.sin(t * 1.8) * 0.45
      stPulse = 0.25 + 0.55 * math.abs(scan)
      dotSpin = t * 24
    else
      stOffY = math.sin(t * 1.7 + 0.9) * 0.4
      stRotZ = math.sin(t * 1.1 + 0.5) * 0.3
    end

    HUD.stPanel:setPos(-stOffX, 56 - stOffY, 0)
    HUD.stPanel:setRot(-2.8 + sp + stRotX, -9.5 - sy + stRotY, stRotZ)
    HUD.stPanel:setScale(stSc, stSc, stSc)

    local hpCol = (hpRatio <= 0.25) and vec(0.98, 0.20, 0.32) or ((hpRatio <= 0.50) and vec(0.98, 0.48, 0.28) or vec(0.20, 0.84, 0.60))
    local foodCol = (food <= 6) and vec(0.98, 0.38, 0.14) or ((food <= 10) and vec(0.98, 0.68, 0.16) or vec(0.96, 0.76, 0.28))
    local stThemeKey = stKey .. ":" .. math.floor(hpRatio * 4) .. ":" .. math.floor(foodRatio * 4)
    if HUD.lastStTheme ~= stThemeKey then
      HUD.lastStTheme = stThemeKey
      pcall(function()
        if HUD.stDot then HUD.stDot:setColor(stCol) end
        if HUD.hpFill then HUD.hpFill:setColor(hpCol) end
        if HUD.foodFill then HUD.foodFill:setColor(foodCol) end
        if HUD.envFill then HUD.envFill:setColor(stCol) end
      end)
    end

    if HUD.stGlowRim then
      pcall(function()
        if glowMul <= 0.02 and stUrg < 2 then
          HUD.stGlowRim:setVisible(false)
        else
          local effGlow = math.max(glowMul, stUrg >= 2 and 0.65 or 0)
          local gOp = clamp(effGlow * (0.12 + stPulse * (stUrg >= 2 and 0.22 or 0.12)), 0, 0.32)
          HUD.stGlowRim:setVisible(true)
          HUD.stGlowRim:setColor(stCol)
          HUD.stGlowRim:setOpacity(gOp)
          HUD.stGlowRim:setScale(1, 1, 1)
        end
      end)
    end

    if HUD.stDot then
      local dSc = 1.0 + stPulse * (stUrg >= 2 and 0.34 or 0.14)
      HUD.stDot:setOffsetRot(0, 0, dotSpin)
      HUD.stDot:setScale(dSc, dSc, dSc)
    end

    if HUD.hpFill then
      local hpPulse = (stKey == "low_hp" or stKey == "crit_hp") and (stPulse * 0.06) or 0
      HUD.hpFill:setScale(clamp(hpRatio + hpPulse, 0.04, 1.0), 1, 1)
    end
    if HUD.foodFill then
      local fdPulse = (stKey == "hungry" or stKey == "starving") and (stPulse * 0.05) or 0
      HUD.foodFill:setScale(clamp(foodRatio + fdPulse, 0.04, 1.0), 1, 1)
    end
    if HUD.envFill then
      local evPulse = (stUrg >= 1) and (stPulse * 0.06) or 0
      HUD.envFill:setScale(clamp(envFill + evPulse, 0.06, 1.0), 1, 1)
    end

    local hpStr = math.ceil(hp) .. "/" .. math.ceil(maxHp)
    local foodStr = math.floor(food + 0.5) .. "/20"
    pcall(function()
      if HUD.txtStTitle and stTitleStr ~= HUD.lastStTitleStr then
        HUD.lastStTitleStr = stTitleStr
        HUD.txtStTitle:setText(stTitleStr)
      end
      if HUD.txtHp and hpStr ~= HUD.lastHpStr then
        HUD.lastHpStr = hpStr
        HUD.txtHp:setText(hpStr)
      end
      if HUD.txtFood and foodStr ~= HUD.lastFoodStr then
        HUD.lastFoodStr = foodStr
        HUD.txtFood:setText(foodStr)
      end
      if HUD.txtEnv and envTag ~= HUD.lastEnvStr then
        HUD.lastEnvStr = envTag
        HUD.txtEnv:setText(envTag)
      end
    end)
  end
end

local function hideAllWorldVfx()
  if VFX.magicCircle then VFX.magicCircle:setVisible(false) end
  for i = 1, VFX.RING_COUNT do if VFX.shocks[i] then VFX.shocks[i]:setVisible(false) end end
  for i = 1, VFX.CUBE_COUNT do if VFX.cubes[i] then VFX.cubes[i]:setVisible(false) end end
  for i = 1, VFX.STAR_COUNT do if VFX.stars[i] then VFX.stars[i]:setVisible(false) end end
  if VFX.root then VFX.root:setVisible(false) end
end

-- Render all detached World-Space 3D Glow VFX smoothly every frame!
function events.world_render(delta)
  if not player:isLoaded() then return end
  if not VFX.root then return end
  if not CONFIG.vfxEnabled then
    if not VFX.wasHidden then
      hideAllWorldVfx()
      VFX.wasHidden = true
    end
    return
  end
  if VFX.wasHidden then
    VFX.root:setVisible(true)
    VFX.wasHidden = false
  end

  local theme = getVfxTheme()
  if VFX.lastTheme ~= CONFIG.vfxPreset then
    VFX.lastTheme = CONFIG.vfxPreset
    pcall(function()
      if VFX.outerRune then VFX.outerRune:setColor(theme.ring) end
      if VFX.innerRune then VFX.innerRune:setColor(theme.secondary) end
      for i = 1, 4 do
        if VFX.pips[i] then VFX.pips[i]:setColor(theme.primary) end
      end
    end)
  end

  local t = state.time + delta * 0.05
  local pPos = player:getPos(delta)
  local firstPerson = renderer and renderer.isFirstPerson and renderer:isFirstPerson() or false
  local eyeX, eyeY, eyeZ = pPos.x, pPos.y + 1.45, pPos.z

  -- 1. Detached World-Space 3D Voxel Cubes & Cross-Stars (trails, bursts, ambient motes, emote helix!)
  local function renderPool(pool, bones, count)
    for i = 1, count do
      local b = bones[i]
      if b then
        local p = pool[i]
        if p.active then
          local u = clamp((p.age + delta * 0.05) / p.life, 0, 1)
          local ix = p.px + (p.x - p.px) * delta
          local iy = p.py + (p.y - p.py) * delta
          local iz = p.pz + (p.z - p.pz) * delta
          -- Hide particles right inside the 1st-person camera eye so view stays unobstructed!
          local tooClose = false
          if firstPerson then
            local dx, dy, dz = ix - eyeX, iy - eyeY, iz - eyeZ
            tooClose = (dx * dx + dy * dy + dz * dz) < 0.36
          end
          if tooClose or u >= 0.995 then
            if p.shown then b:setVisible(false); p.shown = false end
          else
            local fade
            if u < 0.14 then
              fade = u / 0.14
            else
              local k = 1 - (u - 0.14) / 0.86
              fade = k * k
            end
            local sc = math.max(0.02, p.scale0 * fade)
            local rx = p.prx + (p.rx - p.prx) * delta
            local ry = p.pry + (p.ry - p.pry) * delta
            local rz = p.prz + (p.rz - p.prz) * delta
            if not p.shown then b:setVisible(true); p.shown = true end
            b:setPos(ix * 16, iy * 16, iz * 16)
            b:setRot(rx, ry, rz)
            b:setScale(sc, sc, sc)
            if p.col and b.setColor then b:setColor(p.col) end
          end
        elseif p.shown then
          b:setVisible(false)
          p.shown = false
        end
      end
    end
  end
  renderPool(VFX.cubePool, VFX.cubes, VFX.CUBE_COUNT)
  renderPool(VFX.starPool, VFX.stars, VFX.STAR_COUNT)

  -- 2. Ground-locked expanding square Shockwave Rings (stay at exact jump/landing block in world space!)
  for i = 1, VFX.RING_COUNT do
    local sb = VFX.shocks[i]
    if sb then
      local r = VFX.rings[i]
      if r.active then
        local u = clamp((r.age + delta * 0.05) / r.life, 0, 1)
        local ease = 1 - (1 - u) * (1 - u) * (1 - u)
        local s = r.s0 + (r.s1 - r.s0) * ease
        local fade = math.max(0.02, (1 - u) * 0.88)
        if not r.shown then sb:setVisible(true); r.shown = true end
        sb:setPos(r.x * 16, r.y * 16, r.z * 16)
        sb:setScale(s, fade, s)
        if sb.setColor then sb:setColor(r.useSec and theme.secondary or theme.ring) end
        if sb.setOpacity then sb:setOpacity(fade) end
      elseif r.shown then
        sb:setVisible(false)
        r.shown = false
      end
    end
  end

  -- 3. Ground-aligned Voxel Magic Rune Circle during star_cast / fox_spin emotes
  local emB = lerp(state.prev.emoteBlend, state.emoteBlend, delta)
  local showMagic = emB > 0.08 and (state.activeEmote == "star_cast" or state.activeEmote == "fox_spin")
  if VFX.magicCircle then
    VFX.magicCircle:setVisible(showMagic)
    if showMagic then
      local ringScale = ((state.activeEmote == "star_cast") and 1.15 or 0.96) * clamp(emB * 1.25, 0.05, 1.0)
      VFX.magicCircle:setPos(pPos.x * 16, (pPos.y + 0.04) * 16, pPos.z * 16)
      VFX.magicCircle:setScale(ringScale, 1, ringScale)
      if VFX.outerRune then
        VFX.outerRune:setOffsetRot(0, t * ((state.activeEmote == "fox_spin") and 180 or 78), 0)
      end
      if VFX.innerRune then
        VFX.innerRune:setOffsetRot(0, -t * 120, 0)
      end
      for i = 1, 4 do
        local pip = VFX.pips[i]
        if pip then
          local a = t * 2.2 + ((i - 1) / 4) * math.pi * 2
          pip:setPos(math.cos(a) * 18.0, 2.8 + math.sin(t * 4.2 + i) * 1.3, math.sin(a) * 18.0)
          pip:setOffsetRot(t * 115, t * 145, 0)
        end
      end
    end
  end
end

-- Multiplayer-synced Pings
function pings.setEmote(emoteId)
  if emoteId == "none" or (emoteId == "sit_wag" and state.activeEmote == "sit_wag") then
    state.activeEmote = "none"
    state.emoteDuration = 0
    return
  end
  state.activeEmote = emoteId
  state.renderEmote = emoteId
  state.emoteTime = 0
  if emoteId == "wave" then
    state.emoteDuration = 3.2
    squashSpring.currVel = squashSpring.currVel + 1.45
  elseif emoteId == "fox_spin" then
    state.emoteDuration = 2.35
    squashSpring.currVel = squashSpring.currVel + 1.55
  elseif emoteId == "happy_hop" then
    state.emoteDuration = 2.8
    squashSpring.currVel = squashSpring.currVel + 2.1
  elseif emoteId == "star_cast" then
    state.emoteDuration = 4.2
    squashSpring.currVel = squashSpring.currVel + 1.25
  else
    state.emoteDuration = 0
    squashSpring.currVel = squashSpring.currVel - 1.65
  end
  if player:isLoaded() and emoteId ~= "none" then
    local pPos = player:getPos()
    triggerShockwave(pPos, 0.32, 1.75, 0.62, false)
    triggerShockwave(pPos, 0.20, 1.18, 0.48, true)
    spawnVfxBurst(pPos + vec(0, 0.85, 0), 10, nil, 2.2, 1.8, 2.2)
  end
end

-- ============================================================================
-- Multiplayer PatPat Mod & Figura Cross-Avatar PetPet / PatPat Compatibility
-- ============================================================================
local PAT = {
  inCd = 0,
  outStartTime = -99,
  outCd = 0,
  otherSwing = {},
}

function PAT.onPatted(strength)
  if not CONFIG.patPatCompat or PAT.inCd > 0 then return end
  local s = clamp(tonumber(strength) or 1.0, 0.5, 1.4)
  PAT.inCd = 0.36
  state.headPatEnergy = 1.0
  squashSpring.currSolved = clamp(0.86 - (s - 1.0) * 0.04, 0.80, 0.90)
  squashSpring.currVel = squashSpring.currVel - 2.05 * s
  earLBase.pitch.currVel = earLBase.pitch.currVel - 2.6 * s
  earRBase.pitch.currVel = earRBase.pitch.currVel - 2.6 * s
  earLBase.roll.currVel = earLBase.roll.currVel + 3.0 * s
  earRBase.roll.currVel = earRBase.roll.currVel - 3.0 * s
  for i = 1, TAIL_COUNT do
    local sgn = (i % 2 == 1) and 1 or -1
    tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel + sgn * (2.0 + (i - 1) * 0.45)
  end
  state.forceSolve = true
  if player:isLoaded() then
    local pPos = player:getPos()
    spawnVfxBurst(pPos + vec(0, 1.56, 0), 4, "minecraft:heart")
    playCuteSound("minecraft:entity.cat.purr", 0.24, 1.26 + math.random() * 0.14)
  end
end

function PAT.tryOutgoingPat()
  if not CONFIG.patPatCompat or PAT.outCd > 0 or not player:isLoaded() then return false end
  if not player:isCrouching() then return false end
  local hitEnt = nil
  pcall(function()
    if player.getTargetedEntity then
      hitEnt = player:getTargetedEntity(4.2)
    end
  end)
  if not hitEnt then return false end
  PAT.outStartTime = state.time - 0.05
  PAT.outCd = 0.34
  pcall(function()
    local u = hitEnt.getUUID and hitEnt:getUUID()
    if u and world and world.avatarVars then
      local av = world.avatarVars()[u]
      if av then
        local fn = av["petpet"] or av["patpat"] or av["patpat.player"]
        if type(fn) == "function" then fn(1.0) end
      end
    end
    local tp = hitEnt.getPos and hitEnt:getPos()
    if tp then
      spawnGlowParticle(tp + vec(0, 1.45, 0), vec(0, 0.08, 0), nil, 0.85, 18, "minecraft:heart")
    end
  end)
  playCuteSound("minecraft:entity.cat.purr", 0.18, 1.38)
  return true
end

-- Expose standard Figura cross-avatar PatPat / PetPet hooks so other Figura players & PatPat bridges can pet us!
pcall(function()
  if avatar and avatar.store then
    avatar:store("petpet", PAT.onPatted)
    avatar:store("patpat", PAT.onPatted)
    avatar:store("patpat.player", PAT.onPatted)
    avatar:store("petpet.noHearts", false)
  end
end)

function pings.triggerHeadPat()
  state.headPatEnergy = 1.0
  squashSpring.currSolved = 0.87
  squashSpring.currVel = squashSpring.currVel - 1.85
  earLBase.pitch.currVel = earLBase.pitch.currVel - 2.4
  earRBase.pitch.currVel = earRBase.pitch.currVel - 2.4
  earLBase.roll.currVel = earLBase.roll.currVel + 2.8
  earRBase.roll.currVel = earRBase.roll.currVel - 2.8
  for i = 1, TAIL_COUNT do
    local sgn = (i % 2 == 1) and 1 or -1
    tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel + sgn * (1.8 + (i - 1) * 0.4)
  end
  if player:isLoaded() then
    local pPos = player:getPos()
    spawnVfxBurst(pPos + vec(0, 1.55, 0), 4, "minecraft:heart")
    playCuteSound("minecraft:entity.cat.purr", 0.24, 1.28 + math.random() * 0.12)
  end
end

function pings.triggerTailPoke()
  state.tailPokeEnergy = 1.0
  state.tailPokeDir = -state.tailPokeDir
  local dir = state.tailPokeDir
  squashSpring.currVel = squashSpring.currVel + 1.1
  for i = 1, TAIL_COUNT do
    tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel + dir * (4.2 + (i - 1) * 1.35)
    tailSprings[i].pitch.currVel = tailSprings[i].pitch.currVel + 2.2 + (i - 1) * 0.55
  end
  earLBase.pitch.currVel = earLBase.pitch.currVel + 1.8
  earRBase.pitch.currVel = earRBase.pitch.currVel + 1.8
  if player:isLoaded() then
    local tailPos = getBoneWorldPos(VFX.tailTip, player:getPos() + vec(0, 0.65, 0))
    spawnVfxBurst(tailPos, 10, nil, 1.8, 1.6, 2.0)
  end
end

local function applyReactionLocal(kind)
  local pPos = player:isLoaded() and player:getPos() or nil
  if kind == "ear_boop" then
    state.earBoopEnergy = 1.0
    state.earBoopSide = -state.earBoopSide
    if state.earBoopSide == -1 then
      earLBase.roll.currVel = earLBase.roll.currVel + 6.2
      earLBase.pitch.currVel = earLBase.pitch.currVel - 3.8
      earLTip.roll.currVel = earLTip.roll.currVel + 5.4
      antLBase.roll.currVel = antLBase.roll.currVel + 3.5
    else
      earRBase.roll.currVel = earRBase.roll.currVel - 6.2
      earRBase.pitch.currVel = earRBase.pitch.currVel - 3.8
      earRTip.roll.currVel = earRTip.roll.currVel - 5.4
      antRBase.roll.currVel = antRBase.roll.currVel - 3.5
    end
    squashSpring.currVel = squashSpring.currVel - 0.7
    if pPos then
      local earBone = (state.earBoopSide == -1) and VFX.antL or VFX.antR
      spawnVfxBurst(getBoneWorldPos(earBone, pPos + vec(0, 1.5, 0)), 7, nil, 1.35, 1.4, 1.8)
    end
  elseif kind == "sneeze" then
    state.sneezeTimer = 1.15
    state.sneezeFired = false
    squashSpring.currVel = squashSpring.currVel + 1.05
    earLBase.pitch.currVel = earLBase.pitch.currVel - 1.8
    earRBase.pitch.currVel = earRBase.pitch.currVel - 1.8
  elseif kind == "wet_shake" then
    state.wetShakeEnergy = 1.0
    squashSpring.currVel = squashSpring.currVel - 0.9
    for i = 1, TAIL_COUNT do
      local sgn = (i % 2 == 1) and 1 or -1
      tailSprings[i].roll.currVel = tailSprings[i].roll.currVel + sgn * 4.5
      tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel - sgn * 3.8
    end
    if pPos and CONFIG.vfxEnabled then
      local dropCols = { vec(0.30, 0.76, 1.0), vec(0.55, 0.89, 1.0), vec(0.85, 0.96, 1.0) }
      for i = 1, 14 do
        local ang = (i / 14) * math.pi * 2 + math.random() * 0.25
        local spd = 2.0 + math.random() * 1.5
        spawnWorldParticle(
          false,
          pPos + vec(math.cos(ang) * 0.28, 0.55 + math.random() * 0.85, math.sin(ang) * 0.28),
          vec(math.cos(ang) * spd, 1.0 + math.random() * 1.2, math.sin(ang) * spd),
          0.55 + math.random() * 0.35,
          0.95 + math.random() * 0.35,
          5.2,
          1.4,
          dropCols[(i % 3) + 1]
        )
      end
    end
  elseif kind == "hurt_flinch" then
    state.hurtFlinchEnergy = 1.0
    squashSpring.currSolved = 0.86
    squashSpring.currVel = squashSpring.currVel - 2.6
    bodyPitchSpring.currVel = bodyPitchSpring.currVel - 3.2
    earLBase.pitch.currVel = earLBase.pitch.currVel - 5.5
    earRBase.pitch.currVel = earRBase.pitch.currVel - 5.5
    earLBase.roll.currVel = earLBase.roll.currVel + 4.6
    earRBase.roll.currVel = earRBase.roll.currVel - 4.6
    antLBase.pitch.currVel = antLBase.pitch.currVel - 4.5
    antRBase.pitch.currVel = antRBase.pitch.currVel - 4.5
    for i = 1, TAIL_COUNT do
      tailSprings[i].pitch.currVel = tailSprings[i].pitch.currVel - (2.8 + (i - 1) * 0.6)
    end
    if pPos and CONFIG.vfxEnabled then
      local hurtCols = { vec(1.0, 0.28, 0.41), vec(1.0, 0.48, 0.58), vec(1.0, 0.77, 0.81) }
      for i = 1, 12 do
        local ang = (i / 12) * math.pi * 2 + math.random() * 0.3
        local spd = 1.6 + math.random() * 1.4
        spawnWorldParticle(
          i % 2 == 1,
          pPos + vec(0, 0.95, 0),
          vec(math.cos(ang) * spd, 0.9 + math.random() * 1.3, math.sin(ang) * spd),
          0.48 + math.random() * 0.3,
          1.05 + math.random() * 0.35,
          3.4,
          1.8,
          hurtCols[(i % 3) + 1]
        )
      end
    end
  elseif kind == "eat_treat" then
    state.eatTreatEnergy = 1.0
    squashSpring.currVel = squashSpring.currVel + 1.15
    earLBase.pitch.currVel = earLBase.pitch.currVel + 2.2
    earRBase.pitch.currVel = earRBase.pitch.currVel + 2.2
    for i = 1, TAIL_COUNT do
      local sgn = (i % 2 == 1) and 1 or -1
      tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel + sgn * (2.6 + (i - 1) * 0.65)
    end
    if pPos then
      spawnVfxBurst(pPos + vec(0, 1.45, 0), 4, "minecraft:heart")
      playCuteSound("minecraft:entity.generic.eat", 0.22, 1.24)
    end
  elseif kind == "sleepy_yawn" then
    state.sleepyYawnEnergy = 1.0
    squashSpring.currVel = squashSpring.currVel + 0.85
    earLBase.pitch.currVel = earLBase.pitch.currVel - 1.8
    earRBase.pitch.currVel = earRBase.pitch.currVel - 1.8
    earLBase.roll.currVel = earLBase.roll.currVel + 2.1
    earRBase.roll.currVel = earRBase.roll.currVel - 2.1
    if pPos and CONFIG.vfxEnabled then
      local dreamCols = { vec(0.77, 0.71, 1.0), vec(0.58, 0.77, 1.0), vec(0.96, 0.82, 1.0) }
      for i = 1, 8 do
        local ang = (i / 8) * math.pi * 2
        spawnWorldParticle(i % 2 == 0, pPos + vec(math.cos(ang) * 0.25, 1.5, math.sin(ang) * 0.25), vec(math.cos(ang) * 0.25, 0.65 + math.random() * 0.4, math.sin(ang) * 0.25), 1.25, 0.85, -0.1, 1.2, dreamCols[(i % 3) + 1])
      end
    end
  elseif kind == "shy_blush" then
    state.shyBlushEnergy = 1.0
    squashSpring.currVel = squashSpring.currVel - 0.95
    earLBase.pitch.currVel = earLBase.pitch.currVel - 2.2
    earRBase.pitch.currVel = earRBase.pitch.currVel - 2.2
    earLBase.roll.currVel = earLBase.roll.currVel + 2.4
    earRBase.roll.currVel = earRBase.roll.currVel - 2.4
    if pPos then
      spawnVfxBurst(pPos + vec(0, 1.5, 0), 5, "minecraft:heart")
      if CONFIG.vfxEnabled then
        local blushCols = { vec(1.0, 0.50, 0.72), vec(1.0, 0.70, 0.84), vec(1.0, 0.38, 0.60) }
        for i = 1, 8 do
          local ang = (i / 8) * math.pi * 2
          spawnWorldParticle(true, pPos + vec(math.cos(ang) * 0.28, 1.42, math.sin(ang) * 0.28), vec(math.cos(ang) * 0.5, 0.85, math.sin(ang) * 0.5), 1.0, 0.9, 0.4, 1.6, blushCols[(i % 3) + 1])
        end
      end
    end
  elseif kind == "victory_cheer" then
    state.victoryCheerEnergy = 1.0
    squashSpring.currVel = squashSpring.currVel + 1.85
    earLBase.pitch.currVel = earLBase.pitch.currVel + 3.2
    earRBase.pitch.currVel = earRBase.pitch.currVel + 3.2
    for i = 1, TAIL_COUNT do
      local sgn = (i % 2 == 1) and 1 or -1
      tailSprings[i].yaw.currVel = tailSprings[i].yaw.currVel + sgn * (3.6 + (i - 1) * 0.8)
    end
    if pPos then
      triggerShockwave(pPos, 0.30, 1.85, 0.65, false)
      triggerShockwave(pPos, 0.18, 1.25, 0.50, true)
      spawnVfxBurst(pPos + vec(0, 1.1, 0), 10, nil, 2.1, 2.2, 2.5)
      playCuteSound("minecraft:block.amethyst_block.chime", 0.24, 1.35)
    end
  elseif kind == "curious_tilt" then
    state.curiousTiltEnergy = 1.0
    state.curiousTiltDir = -state.curiousTiltDir
    if state.curiousTiltDir == 1 then
      earLBase.pitch.currVel = earLBase.pitch.currVel + 3.2
      earRBase.roll.currVel = earRBase.roll.currVel - 3.6
    else
      earRBase.pitch.currVel = earRBase.pitch.currVel + 3.2
      earLBase.roll.currVel = earLBase.roll.currVel + 3.6
    end
    if pPos then
      spawnVfxBurst(pPos + vec(0, 1.62, 0), 6, nil, 1.1, 1.25, 1.4)
    end
  end
  state.forceSolve = true
end

function pings.triggerReaction(kind)
  applyReactionLocal(kind)
end

function pings.toggleTailBow(v)
  CONFIG.showTailBow = v
end

function pings.toggleAccessory(v)
  CONFIG.accessoryOn = v
end

function pings.toggleGear(key, v)
  if key == "glasses" then CONFIG.accGlasses = v and true or false end
end

function pings.toggleVfx(v)
  CONFIG.vfxEnabled = v
  if v and not (CONFIG.vfxTrails or CONFIG.vfxAura or CONFIG.vfxImpactRings) then
    CONFIG.vfxTrails = true
    CONFIG.vfxAura = true
    CONFIG.vfxImpactRings = true
  end
end

function pings.setVfxPreset(preset)
  CONFIG.vfxPreset = preset
  VFX.lastTheme = nil
end

function pings.toggleArmor(v)
  CONFIG.showArmor = v and true or false
end

function pings.setArmorMode(m)
  if m ~= "no_helmet" and m ~= "full" and m ~= "boots" then m = "no_helmet" end
  CONFIG.armorMode = m
end

function pings.toggleElytraCape(v)
  CONFIG.showElytraCape = v
end

function pings.setCapePreset(idx)
  CONFIG.capePreset = idx
end

function pings.setOutfitMode(m)
  CONFIG.outfitMode = m
end

function pings.togglePhysicsMode(isNew)
  CONFIG.mode = isNew and "new" or "old"
end

function pings.toggleFootIk(v)
  CONFIG.footIkEnabled = v and true or false
end

function pings.setRestPose(mode)
  if mode ~= "auto" and mode ~= "sit_stair" and mode ~= "sleep" then mode = "auto" end
  CONFIG.restPoseMode = mode
  state.afkTimer = 0
  state.afkYawned = false
end

function pings.toggleAfkSleep(v)
  CONFIG.afkSleepEnabled = v and true or false
  if not CONFIG.afkSleepEnabled then
    state.afkTimer = 0
    state.afkYawned = false
  end
end

-- ============================================================================
-- Analytical 2-Bone Foot & Knee IK + Real Minecraft Terrain Raycasting
-- ============================================================================
local IK = {
  L1 = 0.23,
  L2 = 0.23,
  MAX_STEP = 0.30,
  deltaR = 0,
  deltaL = 0,
  pelvisDrop = 0,
  prevDeltaR = 0,
  prevDeltaL = 0,
  prevPelvisDrop = 0,
}

function IK.solveLeg(tz, ty)
  local safeY = math.min(-0.04, ty)
  local d = clamp(math.sqrt(tz * tz + safeY * safeY), 0.11, IK.L1 + IK.L2 - 0.002)
  local baseAngle = _atan2(tz, -safeY)
  local cosKnee = clamp((d * d - IK.L1 * IK.L1 - IK.L2 * IK.L2) / (2 * IK.L1 * IK.L2), -0.96, 0.9999)
  local kneeFlex = math.acos(cosKnee)
  local cosHipOff = clamp((IK.L1 * IK.L1 + d * d - IK.L2 * IK.L2) / (2 * IK.L1 * d), -1, 1)
  local hipOff = math.acos(cosHipOff)
  return -(baseAngle + hipOff), clamp(kneeFlex, 0, 2.25)
end

function IK.probeFootDelta(worldX, baseY, worldZ)
  if not raycast or not raycast.block then return 0 end
  local ok, block, hitPos = pcall(function()
    return raycast:block(vec(worldX, baseY + 0.55, worldZ), vec(worldX, baseY - 0.55, worldZ), "COLLIDER")
  end)
  if ok and hitPos and block and (not block.isAir or not block:isAir()) then
    return clamp(hitPos.y - baseY, -IK.MAX_STEP, IK.MAX_STEP)
  end
  return 0
end

function IK.step(dt, grounded, bodyYawRad)
  IK.prevDeltaR = IK.deltaR
  IK.prevDeltaL = IK.deltaL
  IK.prevPelvisDrop = IK.pelvisDrop
  local damp = 1 - math.exp(-16 * dt)
  local active = CONFIG.footIkEnabled and grounded and (state.elytraBlend < 0.1) and (state.swimBlend < 0.1) and (state.rideBlend < 0.1) and (state.crawlBlend < 0.1) and (state.sitStairBlend < 0.1) and (state.sleepBlend < 0.1) and (not (state.renderEmote == "sit_wag" and state.emoteBlend > 0.25))
  if active and player:isLoaded() then
    local pPos = player:getPos()
    local fwdX, fwdZ = -math.sin(bodyYawRad), math.cos(bodyYawRad)
    local rgtX, rgtZ = -math.cos(bodyYawRad), -math.sin(bodyYawRad)
    local stride = math.sin(state.walkPhase) * clamp(state.walkStrength, 0, 1.35) * (1 - state.emoteBlend)
    local fOffR = -math.sin(stride * 0.66) * 0.28
    local fOffL = -math.sin(-stride * 0.66) * 0.28
    local rawR = IK.probeFootDelta(pPos.x + rgtX * 0.094 + fwdX * fOffR, pPos.y, pPos.z + rgtZ * 0.094 + fwdZ * fOffR)
    local rawL = IK.probeFootDelta(pPos.x - rgtX * 0.094 + fwdX * fOffL, pPos.y, pPos.z - rgtZ * 0.094 + fwdZ * fOffL)
    IK.deltaR = IK.deltaR + (rawR - IK.deltaR) * damp
    IK.deltaL = IK.deltaL + (rawL - IK.deltaL) * damp
    local targetDrop = clamp(math.min(IK.deltaR, IK.deltaL), -IK.MAX_STEP * 0.85, 0)
    IK.pelvisDrop = IK.pelvisDrop + (targetDrop - IK.pelvisDrop) * damp
  else
    IK.deltaR = IK.deltaR * (1 - damp)
    IK.deltaL = IK.deltaL * (1 - damp)
    IK.pelvisDrop = IK.pelvisDrop * (1 - damp)
  end
end

function EVENTS.triggerVfx(kind)
  if not player:isLoaded() then return end
  local pPos = player:getPos()
  local theme = getVfxTheme()
  local iceCol = vec(0.45, 0.85, 1.0)
  local scorchedCol = vec(1.0, 0.36, 0.32)
  local emberCol = vec(1.0, 0.72, 0.42)
  if kind == "ice_shatter" then
    if CONFIG.vfxEnabled then
      triggerShockwave(pPos, 0.30, 2.05, 0.58, false)
      spawnVfxBurst(pPos + vec(0, 0.9, 0), 8, iceCol, 2.1, 1.9, 1.8)
      spawnVfxBurst(pPos + vec(0, 0.95, 0), 4, scorchedCol, 1.8, 1.7, 1.5)
    end
  elseif kind == "shattered_finale" or kind == "overdrive_storm" or kind == "frostbite_drop" then
    if CONFIG.vfxEnabled then
      triggerShockwave(pPos, 0.32, 1.9, 0.54, false)
      spawnVfxBurst(pPos + vec(0, 0.9, 0), 8, iceCol, 1.9, 1.8, 1.6)
    end
  elseif kind == "scorched_surge" or kind == "scorched_peak" then
    if CONFIG.vfxEnabled then
      triggerShockwave(pPos, 0.32, 1.8, 0.52, true)
      spawnVfxBurst(pPos + vec(0, 0.9, 0), 6, scorchedCol, 1.8, 1.9, 1.4)
      spawnVfxBurst(pPos + vec(0, 1.0, 0), 4, emberCol, 1.5, 2.0, 1.2)
    end
  elseif kind == "glitch_step" or kind == "glitch_swell" or kind == "staccato_lock" then
    if CONFIG.vfxEnabled then
      triggerShockwave(pPos, 0.35, 1.55, 0.36, true)
      spawnVfxBurst(pPos + vec(0, 0.95, 0), 6, vec(0.40, 0.91, 0.98), 2.1, 0.6, 0.4)
    end
  elseif kind == "frost_riser" then
    if CONFIG.vfxEnabled then
      triggerShockwave(pPos, 1.65, 0.35, 0.68, false)
      spawnVfxBurst(pPos + vec(0, 0.4, 0), 8, iceCol, 0.95, 2.0, -0.25)
    end
  elseif kind == "calm_interlude" then
    if CONFIG.vfxEnabled then
      spawnVfxBurst(pPos + vec(0, 1.8, 0), 6, vec(0.88, 0.97, 1.0), 0.6, 0.12, 0.38)
    end
  end
end

function pings.toggleChristmas(enabled)
  CONFIG.christmasOutfit = enabled and true or false
  pcall(function()
    if UI_ACTIONS.xmasStyle and UI_ACTIONS.xmasStyle.setToggled then
      UI_ACTIONS.xmasStyle:setToggled(CONFIG.christmasOutfit)
    end
  end)
end

function pings.toggleEnvReactions(enabled)
  CONFIG.envReactions = enabled and true or false
end

function pings.toggleHudStatusAlert(enabled)
  CONFIG.hudStatusAlert = enabled and true or false
end

function pings.toggleCustomFpHands(enabled)
  CONFIG.customFpHands = enabled and true or false
end

function pings.toggleCuteSounds(enabled)
  CONFIG.cuteSounds = enabled and true or false
end

function pings.togglePatPatCompat(enabled)
  CONFIG.patPatCompat = enabled and true or false
end

function pings.toggleTerrainFootsteps(enabled)
  CONFIG.terrainFootsteps = enabled and true or false
end

function pings.toggleHolster(enabled)
  CONFIG.holsterEnabled = enabled and true or false
end

function pings.toggleSocialUi(enabled)
  CONFIG.socialUiEnabled = enabled and true or false
  if not CONFIG.socialUiEnabled then state.social.uiMode = 0 end
end

function pings.toggleSocialLook(enabled)
  CONFIG.socialLookEnabled = enabled and true or false
end

function pings.toggleLanternPose(enabled)
  CONFIG.lanternPoseEnabled = enabled and true or false
end

function pings.setUiMode(mode)
  state.social.uiMode = tonumber(mode) or 0
end

function pings.setHolster(backId, hipId)
  state.holster.backId = (type(backId) == "string") and backId or ""
  state.holster.hipId = (type(hipId) == "string") and hipId or ""
end

-- Host-only Chat Keyword Emotes (always returns original msg untouched; ignores /commands!)
if host:isHost() then
  pcall(function()
    events.CHAT_SEND_MESSAGE:register(function(msg)
      if CONFIG.socialUiEnabled and type(msg) == "string" and state.social.chatEmoteCd <= 0 then
        local trimmed = msg:match("^%s*(.-)%s*$") or ""
        if trimmed ~= "" and trimmed:sub(1, 1) ~= "/" then
          local low = " " .. string.lower(trimmed) .. " "
          if low:find("[%s%p]hi[%s%p]") or low:find("[%s%p]hello[%s%p]") or low:find("[%s%p]hey[%s%p]") or low:find("[%s%p]yo[%s%p]")
            or low:find("chao") or low:find("chào") or low:find("[%s%p]bye[%s%p]") or low:find("[%s%p]bb[%s%p]") or low:find("o/") then
            pings.setEmote("wave")
            state.social.chatEmoteCd = 1.6
          elseif low:find("<3") or low:find("love") or low:find("[%s%p]iu[%s%p]") or low:find("yeu") or low:find("yêu")
            or low:find("[%s%p]ty[%s%p]") or low:find("tysm") or low:find("thanks") or low:find("cam on") or low:find("cảm ơn") or low:find("uwu") then
            pings.triggerReaction("shy_blush")
            state.social.chatEmoteCd = 1.6
          elseif low:find("haha") or low:find("hehe") or low:find("hihi") or low:find("[%s%p]lol[%s%p]") or low:find("lmao")
            or low:find("[%s%p]gg[%s%p]") or low:find("yay") or low:find(":d") or low:find("[%s%p]xd[%s%p]") then
            pings.triggerReaction("victory_cheer")
            state.social.chatEmoteCd = 1.6
          elseif low:find("[%s%p]gn[%s%p]") or low:find("goodnight") or low:find("zzz") or low:find("ngu") or low:find("ngủ") or low:find("sleep") then
            pings.triggerReaction("sleepy_yawn")
            state.social.chatEmoteCd = 1.6
          elseif low:find("cry") or low:find("huhu") or low:find("[%s%p]hic[%s%p]") or low:find(":%(") or low:find("t_t") then
            pings.triggerReaction("curious_tilt")
            state.social.chatEmoteCd = 1.6
          end
        end
      end
      return msg
    end)
  end)
end

function EVENTS.triggerLocal(evId)
  local sp = EVENTS.specs[evId]
  if not sp then return end
  EVENTS.activeId = evId
  EVENTS.age = 0
  EVENTS.duration = sp.dur
  EVENTS.mood = sp.mood
  EVENTS.label = sp.label
  EVENTS.env = 1.0
  EVENTS.jitter = sp.jitter
  EVENTS.triggerVfx(sp.vfx)
  if sp.react then
    applyReactionLocal(sp.react)
  end
end

function pings.triggerSpecialEvent(evId)
  EVENTS.triggerLocal(evId)
end

-- Action Wheel (Press B in Minecraft — 2 streamlined pages, max 8 slots/page; all smart immersion features run automatically in the background!)
do
local mainPage = action_wheel:newPage("Emote & Cảm xúc")
local stylePage = action_wheel:newPage("Ngoại hình & Hiệu ứng")
UI_ACTIONS.pageNames[mainPage] = "Emote & Cảm xúc"
UI_ACTIONS.pageNames[stylePage] = "Ngoại hình & Hiệu ứng"
action_wheel:setPage(mainPage)

local C_BASE = vec(0.14, 0.16, 0.22)
local C_HOVER = vec(0.94, 0.71, 0.16)
local C_TOGGLE = vec(0.15, 0.56, 0.44)
local C_NAV = vec(0.22, 0.24, 0.32)

  local function styleAct(act, offTitle, itemId, onTitle, baseCol, togCol)
    act:setTitle(offTitle):setItem(itemId):setColor(baseCol or C_BASE):setHoverColor(C_HOVER)
    if onTitle then
      act:setToggleTitle(onTitle):setToggleColor(togCol or C_TOGGLE)
    end
    UI_ACTIONS.wheelTitles[act] = { off = offTitle, on = onTitle }
    return act
  end

  local function setActTitle(act, offTitle, onTitle)
    act:setTitle(offTitle)
    if onTitle then act:setToggleTitle(onTitle) end
    UI_ACTIONS.wheelTitles[act] = { off = offTitle, on = onTitle }
  end

-- Page 1: Emote & Cảm xúc (8 clean slots <= 8 max)
styleAct(mainPage:newAction(), "Vẫy tay (Phải: Nhảy vui)", "minecraft:feather")
  :onLeftClick(function() pings.setEmote("wave") end)
  :onRightClick(function() pings.setEmote("happy_hop") end)

UI_ACTIONS.restPose = styleAct(
  mainPage:newAction(),
  "Ngồi vẫy đuôi (Phải: Nghỉ Tự động)",
  "minecraft:oak_stairs"
)
UI_ACTIONS.restPose:onLeftClick(function()
  pings.setEmote("sit_wag")
end):onRightClick(function()
  local nextM = (CONFIG.restPoseMode == "auto") and "sit_stair" or ((CONFIG.restPoseMode == "sit_stair") and "sleep" or "auto")
  pings.setRestPose(nextM)
  local lbl = (nextM == "sit_stair") and "Ngồi bậc thang" or ((nextM == "sleep") and "Ngủ cuộn tròn" or "Tự động")
  setActTitle(UI_ACTIONS.restPose, "Ngồi vẫy đuôi (Phải: Nghỉ " .. lbl .. ")")
end)

styleAct(mainPage:newAction(), "Xoa đầu (Phải: Trêu đuôi)", "minecraft:poppy")
  :onLeftClick(function() pings.triggerHeadPat() end)
  :onRightClick(function() pings.triggerTailPoke() end)

styleAct(mainPage:newAction(), "Ngại ngùng (Phải: Nghiêng đầu)", "minecraft:pink_tulip")
  :onLeftClick(function() pings.triggerReaction("shy_blush") end)
  :onRightClick(function() pings.triggerReaction("curious_tilt") end)

styleAct(mainPage:newAction(), "Hắt xì (Phải: Rũ nước)", "minecraft:snowball")
  :onLeftClick(function() pings.triggerReaction("sneeze") end)
  :onRightClick(function() pings.triggerReaction("wet_shake") end)

styleAct(mainPage:newAction(), "Ăn mừng (Phải: Ngáp ngủ)", "minecraft:firework_rocket")
  :onLeftClick(function() pings.triggerReaction("victory_cheer") end)
  :onRightClick(function() pings.triggerReaction("sleepy_yawn") end)

styleAct(mainPage:newAction(), "Ăn ngon (Phải: Búng tai)", "minecraft:sweet_berries")
  :onLeftClick(function() pings.triggerReaction("eat_treat") end)
  :onRightClick(function() pings.triggerReaction("ear_boop") end)

styleAct(mainPage:newAction(), "Ngoại hình & Hiệu ứng ->", "minecraft:comparator", nil, C_NAV)
  :onLeftClick(function() action_wheel:setPage(stylePage) end)

-- Page 2: Ngoại hình & Hiệu ứng (8 clean slots <= 8 max; zero technical clutter!)
local OUTFIT_LABELS = { auto = "Tự đổi khi mặc giáp", battle = "Chiến đấu", casual = "Thường phục" }
UI_ACTIONS.xmasStyle = styleAct(
  stylePage:newAction(),
  "Trang phục Noel 3D: Tắt (Phải: " .. (OUTFIT_LABELS[CONFIG.outfitMode] or "Tự động") .. ")",
  "minecraft:spruce_sapling",
  "Trang phục Noel 3D: Đang mặc (Phải: " .. (OUTFIT_LABELS[CONFIG.outfitMode] or "Tự động") .. ")",
  C_BASE,
  C_TOGGLE
)
  :setToggled(CONFIG.christmasOutfit)
  :onToggle(function(s) pings.toggleChristmas(s) end)
UI_ACTIONS.xmasStyle:onRightClick(function()
  local nextMode = (CONFIG.outfitMode == "auto") and "battle" or ((CONFIG.outfitMode == "battle") and "casual" or "auto")
  pings.setOutfitMode(nextMode)
  local lbl = OUTFIT_LABELS[nextMode] or nextMode
  setActTitle(
    UI_ACTIONS.xmasStyle,
    "Trang phục Noel 3D: Tắt (Phải: " .. lbl .. ")",
    "Trang phục Noel 3D: Đang mặc (Phải: " .. lbl .. ")"
  )
end)

local ARMOR_MODE_LABELS = { no_helmet = "Ẩn mũ giữ tai", full = "Đủ bộ cả mũ", boots = "Chỉ đôi giày" }
local armorAction = styleAct(
  stylePage:newAction(),
  "Giáp Vanilla: Ẩn mũ giữ tai [TẮT] (Phải đổi)",
  "minecraft:iron_boots",
  "Giáp Vanilla: Ẩn mũ giữ tai [BẬT] (Phải đổi)"
)
  :setToggled(CONFIG.showArmor)
  :onToggle(function(s) pings.toggleArmor(s) end)
armorAction:onRightClick(function()
  local nextM = (CONFIG.armorMode == "no_helmet") and "full" or ((CONFIG.armorMode == "full") and "boots" or "no_helmet")
  pings.setArmorMode(nextM)
  local lbl = ARMOR_MODE_LABELS[nextM] or nextM
  setActTitle(armorAction, "Giáp Vanilla: " .. lbl .. " [TẮT] (Phải đổi)", "Giáp Vanilla: " .. lbl .. " [BẬT] (Phải đổi)")
end)

local CAPE_LABELS = { "Khít vai", "Lùi né đuôi", "Cao vai", "Ẩn Cape" }
local capeAction = styleAct(
  stylePage:newAction(),
  "Cape & Elytra: Khít vai [TẮT] (Phải đổi)",
  "minecraft:elytra",
  "Cape & Elytra: Khít vai [BẬT] (Phải đổi)"
)
  :setToggled(CONFIG.showElytraCape)
  :onToggle(function(s) pings.toggleElytraCape(s) end)
capeAction:onRightClick(function()
  local nextPreset = (CONFIG.capePreset % 4) + 1
  pings.setCapePreset(nextPreset)
  local lbl = CAPE_LABELS[nextPreset]
  setActTitle(capeAction, "Cape & Elytra: " .. lbl .. " [TẮT] (Phải đổi)", "Cape & Elytra: " .. lbl .. " [BẬT] (Phải đổi)")
end)

local gearTailAction = styleAct(
  stylePage:newAction(),
  "Kính Voxel: Tắt (Phải: Băng đuôi " .. (CONFIG.showTailBow and "Bật" or "Tắt") .. ")",
  "minecraft:glass_pane",
  "Kính Voxel: Đang đeo (Phải: Băng đuôi " .. (CONFIG.showTailBow and "Bật" or "Tắt") .. ")"
)
  :setToggled(CONFIG.accGlasses)
  :onToggle(function(s) pings.toggleGear("glasses", s) end)
gearTailAction:onRightClick(function()
  local nextBow = not CONFIG.showTailBow
  pings.toggleTailBow(nextBow)
  local bowLbl = nextBow and "Bật" or "Tắt"
  setActTitle(
    gearTailAction,
    "Kính Voxel: Tắt (Phải: Băng đuôi " .. bowLbl .. ")",
    "Kính Voxel: Đang đeo (Phải: Băng đuôi " .. bowLbl .. ")"
  )
end)

local vfxAction = styleAct(
  stylePage:newAction(),
  "Glow VFX: " .. getVfxTheme().label .. " [TẮT] (Phải đổi màu)",
  "minecraft:amethyst_shard",
  "Glow VFX: " .. getVfxTheme().label .. " [BẬT] (Phải đổi màu)"
)
  :setToggled(CONFIG.vfxEnabled)
  :onToggle(function(s) pings.toggleVfx(s) end)
vfxAction:onRightClick(function()
  local nextP = (CONFIG.vfxPreset == "glacier") and "starlight" or ((CONFIG.vfxPreset == "starlight") and "sakura" or "glacier")
  pings.setVfxPreset(nextP)
  local lbl = (VFX_THEMES[nextP] and VFX_THEMES[nextP].label) or nextP
  setActTitle(vfxAction, "Glow VFX: " .. lbl .. " [TẮT] (Phải đổi màu)", "Glow VFX: " .. lbl .. " [BẬT] (Phải đổi màu)")
end)

local SPECIAL_EV_LIST = {
  { id = "frost_burst", label = "Bão Tuyết" },
  { id = "scorched_overdrive", label = "Lửa Scorched" },
  { id = "glitch_pulse", label = "Nhiễu Glitch" },
  { id = "ice_shatter", label = "Vỡ Băng" },
  { id = "void_calm", label = "Khoảng Lặng" },
}
local specialEvIdx = 0
local glowEvAction = styleAct(
  stylePage:newAction(),
  "Lấp lánh tai Rei: Tắt (Phải: Sự kiện VFX)",
  "minecraft:amethyst_cluster",
  "Lấp lánh tai Rei: Đang bật (Phải: Sự kiện VFX)"
)
  :setToggled(CONFIG.accessoryOn)
  :onToggle(function(s) pings.toggleAccessory(s) end)
glowEvAction:onRightClick(function()
  specialEvIdx = (specialEvIdx % #SPECIAL_EV_LIST) + 1
  local evItem = SPECIAL_EV_LIST[specialEvIdx]
  pings.triggerSpecialEvent(evItem.id)
  setActTitle(
    glowEvAction,
    "Lấp lánh tai Rei: Tắt (Phải: " .. evItem.label .. ")",
    "Lấp lánh tai Rei: Đang bật (Phải: " .. evItem.label .. ")"
  )
end)

local initCamLbl = (CONFIG.cameraDirector == "cinematic") and "Điện ảnh 5-Shot" or ((CONFIG.cameraDirector == "showcase") and "Showcase" or "Tắt")
local camDirAction = styleAct(
  stylePage:newAction(),
  "Cam F5: " .. initCamLbl .. " · 2.35:1 " .. (CONFIG.cinematicMode and "Bật" or "Tắt"),
  "minecraft:spyglass"
)
camDirAction:onLeftClick(function()
  CONFIG.cameraDirector = (CONFIG.cameraDirector == "off") and "cinematic" or ((CONFIG.cameraDirector == "cinematic") and "showcase" or "off")
  local lbl = (CONFIG.cameraDirector == "cinematic") and "Điện ảnh 5-Shot" or ((CONFIG.cameraDirector == "showcase") and "Showcase" or "Tắt")
  setActTitle(camDirAction, "Cam F5: " .. lbl .. " · 2.35:1 " .. (CONFIG.cinematicMode and "Bật" or "Tắt"))
  if CONFIG.cameraDirector == "off" and host:isHost() then
    pcall(function()
      renderer:setOffsetCameraPivot(nil)
      renderer:setCameraPos(nil)
      renderer:setOffsetCameraRot(nil)
      renderer:setFOV(nil)
    end)
  end
end):onRightClick(function()
  local s = not CONFIG.cinematicMode
  CONFIG.cinematicMode = s
  if s and CONFIG.cameraDirector == "off" then
    CONFIG.cameraDirector = "cinematic"
  elseif (not s) and CONFIG.cameraDirector == "cinematic" then
    CONFIG.cameraDirector = "off"
    if host:isHost() then
      pcall(function()
        renderer:setOffsetCameraPivot(nil)
        renderer:setCameraPos(nil)
        renderer:setOffsetCameraRot(nil)
        renderer:setFOV(nil)
      end)
    end
  end
  local lbl = (CONFIG.cameraDirector == "cinematic") and "Điện ảnh 5-Shot" or ((CONFIG.cameraDirector == "showcase") and "Showcase" or "Tắt")
  setActTitle(camDirAction, "Cam F5: " .. lbl .. " · 2.35:1 " .. (s and "Bật" or "Tắt"))
end)

styleAct(stylePage:newAction(), "<- Quay lại Emote", "minecraft:arrow", nil, C_NAV)
  :onLeftClick(function() action_wheel:setPage(mainPage) end)

-- Quick Minecraft Keybind (adjustable in Figura Keybinds menu: U = HUD 3D Camera)
pcall(function()
  if keybinds and keybinds.newKeybind then
    HUD.keyToggle = keybinds:newKeybind("Bật / Tắt HUD 3D Camera", "key.keyboard.u")
    if HUD.keyToggle and HUD.keyToggle.onPress then
      HUD.keyToggle:onPress(function()
        HUD.toggle()
      end)
    end
  end
end)
end

-- Shared secondary spring tick solver (20 TPS, sub-stepped to 120 Hz)
local function solveSecondaryPhysics(dt, vel, bodyYawRad, grounded, crouch, headPitchRate, worldHeadYawRate)
  local kMul = clamp(CONFIG.stiffness, 0.35, 2.2)
  local dMul = clamp(CONFIG.damping, 0.35, 2.2)
  local gMul = clamp(CONFIG.gravity, 0.0, 2.2)
  local windMul = clamp(CONFIG.wind, 0.0, 2.0)

  -- Convert Minecraft world velocity (blocks/sec) into character-local forward/left frame (exact 1:1 with Web figuraPhysics.ts!)
  -- Minecraft bodyYaw: 0 = +Z (South, left = +X East), 90 = -X (West, left = +Z South), 180 = -Z (North, left = -X West)
  local sinY = math.sin(bodyYawRad)
  local cosY = math.cos(bodyYawRad)
  local fwdX = -sinY
  local fwdZ = cosY
  local leftX = cosY
  local leftZ = sinY

  local localFwdVel = vel.x * fwdX + vel.z * fwdZ
  local localLeftVel = vel.x * leftX + vel.z * leftZ
  local localFwdAcc = state.accel.x * fwdX + state.accel.z * fwdZ
  local localLeftAcc = state.accel.x * leftX + state.accel.z * leftZ

  local t = state.time

  -- Exact 1:1 Web figuraPhysics.ts body squash, tilt & automatic environment/vitals reactions
  local ev = state.env
  local eEn = CONFIG.envReactions and 1 or 0
  local eCold, eRain, eStorm, eHeat, eDark = ev.cold * eEn, ev.rain * eEn, ev.storm * eEn, ev.heat * eEn, ev.dark * eEn
  local eHungry, eDanger, eFire, eLowHp = ev.hungry * eEn, ev.danger * eEn, ev.onFire * eEn, state.lowHpFactor * eEn
  local envShiver = math.sin(t * 28.0) * (eCold * 0.055 + ev.critHp * eEn * 0.045 + eFire * 0.05)
  local envHunch = eCold * 0.10 + eHungry * 0.07 + eLowHp * 0.11

  local sneezeBodyP = (state.sneezeTimer > 0.80) and -0.14 or ((state.sneezeTimer > 0.42) and (0.26 * ((state.sneezeTimer - 0.42) / 0.38)) or 0)
  local wetBodyR = math.sin(t * 34) * state.wetShakeEnergy * 0.24
  local emSq = 0
  if state.emoteBlend > 0.05 then
    local rEm = (state.activeEmote ~= "none") and state.activeEmote or state.renderEmote
    if rEm == "wave" then
      emSq = (math.sin(state.emoteTime * 9.8) * 0.048 + 0.014) * state.emoteBlend
    elseif rEm == "happy_hop" then
      emSq = math.sin(state.emoteTime * 11.2) * 0.078 * state.emoteBlend
    elseif rEm == "sit_wag" then
      emSq = (-0.032 + math.sin(state.emoteTime * 4.2) * 0.028) * state.emoteBlend
    end
  elseif state.victoryCheerEnergy > 0.04 then
    emSq = math.sin(t * 13.5) * 0.075 * state.victoryCheerEnergy
  elseif state.sleepyYawnEnergy > 0.2 then
    local ye = clamp((state.sleepyYawnEnergy - 0.2) / 0.8, 0, 1)
    emSq = math.sin(ye * math.pi) * 0.085
  elseif state.sneezeTimer > 0.05 then
    local snW = (state.sneezeTimer > 0.78) and clamp((1.15 - state.sneezeTimer) / 0.37, 0, 1) or 0
    local snB = (state.sneezeTimer <= 0.78) and math.sin(clamp((state.sneezeTimer - 0.12) / 0.66, 0, 1) * math.pi) or 0
    emSq = snW * 0.085 - snB * 0.125
  elseif state.eatTreatEnergy > 0.04 then
    emSq = math.sin(t * 13.5) * 0.055 * state.eatTreatEnergy
  elseif state.headPatEnergy > 0.04 then
    emSq = (-0.042 + math.sin(t * 7.2) * 0.032) * state.headPatEnergy
  end
  local walkSq = (grounded and state.walkStrength > 0.08 and state.emoteBlend < 0.2)
    and ((math.abs(math.sin(state.walkPhase)) - 0.5) * clamp(state.walkStrength, 0, 1.35) * 0.075) or 0
  stepSpring(squashSpring, clamp(1.0 - crouch * 0.07 + emSq + walkSq, 0.84, 1.16), 124 * kMul, 9.6 * dMul, dt, 0.78, 1.22)
  stepSpring(bodyPitchSpring, clamp(localFwdVel * 0.048, -0.18, 0.28) + crouch * 0.26 + envHunch + sneezeBodyP - state.hurtFlinchEnergy * 0.2, 78 * kMul, 11.5 * dMul, dt, -0.35, 0.45)
  stepSpring(bodyRollSpring, clamp(-localLeftVel * 0.032 - state.yawRate * 0.04 + wetBodyR + envShiver, -0.32, 0.32), 78 * kMul, 11.5 * dMul, dt, -0.35, 0.35)

  local windWave = (math.sin(t * 1.9) * 0.65 + math.sin(t * 3.7 + 1.1) * 0.35) * (windMul + eStorm * 0.75 + eRain * 0.22)
  local envWagDamp = clamp(1 - eHungry * 0.55 - eLowHp * 0.50 - eCold * 0.45 - eHeat * 0.35, 0.25, 1.0)
  local idleWag = (math.sin(t * 2.35) * (CONFIG.mode == "new" and 0.12 or 0.05) + math.sin(t * 4.7) * (CONFIG.mode == "new" and 0.03 or 0)) * envWagDamp

  local restPitches = (CONFIG.mode == "new") and TAIL_REST_NEW or TAIL_REST_OLD
  for i = 1, TAIL_COUNT do
    local seg = tailSprings[i]
    local idx0 = i - 1
    local frac = idx0 / (TAIL_COUNT - 1)
    local segStiff = (84 - frac * 34) * kMul
    local segDamp = (9.6 - frac * 3.6) * dMul

    local parentPitchVel = (CONFIG.mode == "new" and i > 1) and tailSprings[i - 1].pitch.currVel or 0
    local parentYawVel = (CONFIG.mode == "new" and i > 1) and tailSprings[i - 1].yaw.currVel or 0

    local speedStream = -clamp(math.abs(localFwdVel) * (0.042 + frac * 0.025), 0, 0.38)
    local vertDrag = clamp(-vel.y * (0.068 + frac * 0.048) + (grounded and 0 or -state.accel.y * 0.006), -0.55, 0.58)
    local walkBounce = grounded and (math.sin(state.walkPhase * 2 - idx0 * 0.55) * state.walkStrength * 0.085) or 0
    local gravDroop = (gMul - 1.0) * (-0.16 - frac * 0.08) * (1 - state.swimBlend * 0.72)
    local idleBreath = math.sin(t * 1.8 - idx0 * 0.45) * (0.045 + frac * 0.03)

    local patWag = (state.headPatEnergy > 0.01 and (math.sin(t * 10.5 - idx0 * 0.52) * state.headPatEnergy * (0.38 + frac * 0.26)) or 0)
      + (state.eatTreatEnergy > 0.01 and (math.sin(t * 12.2 - idx0 * 0.48) * state.eatTreatEnergy * (0.42 + frac * 0.3)) or 0)
      + (state.victoryCheerEnergy > 0.01 and (math.sin(t * 15.0 - idx0 * 0.52) * state.victoryCheerEnergy * (0.48 + frac * 0.32)) or 0)
      + (state.wetShakeEnergy > 0.01 and (math.sin(t * 32 - idx0 * 0.85) * state.wetShakeEnergy * (0.52 + frac * 0.34)) or 0)
      + (state.elytraBlend > 0.05 and (math.sin(t * 16 - idx0 * 0.9) * state.elytraBlend * (0.08 + frac * 0.12)) or 0)
      + (state.swimBlend > 0.02 and (math.sin(t * 5.2 - idx0 * 0.75) * (0.28 + frac * 0.26) * state.swimBlend) or 0)
      + (state.rideBlend > 0.02 and ((0.28 + frac * 0.14 + math.sin(t * 3.1 - idx0 * 0.55) * 0.12) * state.rideBlend) or 0)
      + (state.crawlBlend > 0.02 and (math.sin(t * 3.6 - idx0 * 0.65) * (0.14 + frac * 0.12) * state.crawlBlend) or 0)
    local envTailFlick = (eDanger * 0.22 + eFire * 0.36) * math.sin(t * 14.5 - idx0 * 0.65) + eCold * 0.26 * (1 - frac * 0.3)
    local friendWag = (state.social.nearFriend or 0) * math.sin(t * 5.2 - idx0 * 0.55) * (0.14 + frac * 0.11)
    local emoteWag = patWag + envTailFlick + friendWag
    if state.activeEmote == "sit_wag" then
      emoteWag = emoteWag + math.sin(t * 5.4 - idx0 * 0.52) * (0.28 + frac * 0.2)
    elseif state.activeEmote == "wave" or state.activeEmote == "happy_hop" then
      emoteWag = emoteWag + math.sin(t * 7.2 - idx0 * 0.55) * (0.22 + frac * 0.18)
    end
    local sitStairTailYaw = (0.46 + frac * 0.18 + math.sin(t * 2.2 - idx0 * 0.55) * (0.14 + frac * 0.14)) * state.sitStairBlend
    local sleepTailYaw = (0.22 + frac * 0.08 + math.sin(t * 1.35 - idx0 * 0.45) * (0.03 + frac * 0.04)) * state.sleepBlend
    local envTailPitch = -(eCold * 0.26 + eRain * 0.22 + eStorm * 0.14 + eHeat * 0.16 + eHungry * 0.20 + eLowHp * 0.24 + eDanger * 0.16 + eFire * 0.28) * (1 + frac * 0.52)
    local emoteFloat = ((state.activeEmote == "star_cast")
      and ((0.18 + math.sin(t * 3.1 - idx0 * 0.5) * 0.08) * state.emoteBlend)
      or (state.headPatEnergy * 0.14 + state.eatTreatEnergy * 0.16 + state.victoryCheerEnergy * 0.22))
      - state.hurtFlinchEnergy * (0.24 + frac * 0.18)
      - state.sleepyYawnEnergy * (0.15 + frac * 0.1)
      - state.elytraBlend * (0.42 + frac * 0.22)
      + (-0.28 - frac * 0.14 + math.sin(t * 2.6 - idx0 * 0.6) * 0.12) * state.swimBlend
      + (0.26 + frac * 0.12) * state.rideBlend
      + (-0.18 - frac * 0.06 + math.sin(t * 3.4 - idx0 * 0.65) * 0.06) * state.crawlBlend
      + (0.18 + frac * 0.08) * state.sitStairBlend
      + (0.26 + frac * 0.10 + math.sin(t * 1.35) * 0.03) * state.sleepBlend
      + envTailPitch

    local targetPitch = restPitches[i] + speedStream + vertDrag + walkBounce + gravDroop + idleBreath + emoteFloat + parentPitchVel * 0.028
    local centrifugalYaw = clamp(-state.yawRate * (0.085 + frac * 0.068) + localLeftVel * (0.055 + frac * 0.035) + localLeftAcc * 0.008, -0.78, 0.78)
    local wagPhase = math.sin(t * 2.4 - idx0 * 0.65) * (0.095 + frac * 0.075) * (CONFIG.mode == "new" and 1 or 0.4) * envWagDamp
      + (grounded and (math.cos(state.walkPhase - idx0 * 0.52) * state.walkStrength * 0.14) or 0)
    local targetYaw = (centrifugalYaw + wagPhase + emoteWag + idleWag * (0.35 + frac * 0.65) + windWave * (0.08 + frac * 0.14)) * (1 - state.sleepBlend * 0.75) + sitStairTailYaw + sleepTailYaw + parentYawVel * 0.035
    local targetRoll = clamp(centrifugalYaw * 0.42 + windWave * 0.08 + math.sin(t * 32 - idx0 * 0.7) * state.wetShakeEnergy * 0.48, -0.62, 0.62)

    local minPitch = (CONFIG.mode == "new" and i == 1) and -0.52 or -0.95
    stepSpring(seg.pitch, targetPitch, segStiff, segDamp, dt, minPitch, 0.98)
    stepSpring(seg.yaw, targetYaw, segStiff * 0.92, segDamp * 0.88, dt, -0.92, 0.92)
    stepSpring(seg.roll, targetRoll, segStiff * 0.85, segDamp * 0.9, dt, -0.65, 0.65)
  end

  -- Ears (exact 1:1 Web inertia + environment/weather/survival ear posture!)
  local earAccelPitch = clamp(-vel.y * 0.055 - localFwdVel * 0.045 - localFwdAcc * 0.012, -0.48, 0.42)
  local earHeadInertia = clamp(-headPitchRate * 0.05, -0.25, 0.25)
  local earTurnYaw = clamp(-worldHeadYawRate * 0.048, -0.32, 0.32)
  local earTurnRoll = clamp(worldHeadYawRate * 0.048 + localLeftVel * 0.024, -0.32, 0.32)
  local earWalkBounce = grounded and (math.sin(state.walkPhase * 2 - 0.35) * state.walkStrength * 0.09) or 0
  local earGravity = (gMul - 1.0) * 0.14
  local twitchL = (state.earTwitchSide == -1) and (math.sin(state.earTwitchEnergy * math.pi * 3) * state.earTwitchEnergy * 0.34) or 0
  local twitchR = (state.earTwitchSide == 1) and (math.sin(state.earTwitchEnergy * math.pi * 3) * state.earTwitchEnergy * 0.34) or 0
  local envEarP = -eRain * 0.28 - eStorm * 0.18 - eCold * 0.24 - eHeat * 0.22 - eHungry * 0.24 - eLowHp * 0.28 - eDanger * 0.38 - eFire * 0.45 + eDark * 0.16
  local envEarR = eRain * 0.34 + eStorm * 0.18 + eCold * 0.26 + eHeat * 0.28 + eHungry * 0.28 + eLowHp * 0.32 + eDanger * 0.22 + eFire * 0.36 - eDark * 0.14
  local envEarScanY = math.sin(t * 2.2) * 0.18 * (eDark + eDanger * 0.6)
  local envEarShiver = math.sin(t * 30.0) * (eCold * 0.065 + ev.critHp * eEn * 0.055 + eFire * 0.08)
  local patFoldP = -state.headPatEnergy * 0.34 - state.hurtFlinchEnergy * 0.55 - state.sleepyYawnEnergy * 0.36 - state.shyBlushEnergy * 0.28 - state.elytraBlend * 0.58 - state.swimBlend * 0.42 - state.crawlBlend * 0.26 - state.sleepBlend * 0.44 + state.victoryCheerEnergy * 0.26 + math.abs(math.sin(t * 13.5)) * state.eatTreatEnergy * 0.18 + envEarP
  local patFoldR = state.headPatEnergy * 0.42 + state.hurtFlinchEnergy * 0.52 + state.sleepyYawnEnergy * 0.38 + state.shyBlushEnergy * 0.32 + state.elytraBlend * 0.24 + state.swimBlend * 0.18 + state.crawlBlend * 0.10 + state.sleepBlend * 0.46 + envEarR
  local wetEarFlop = math.sin(t * 36) * state.wetShakeEnergy * 0.42 + envEarShiver
  local boopL = ((state.earBoopSide == -1) and (state.earBoopEnergy * 0.48) or 0) + ((state.curiousTiltDir == -1) and (state.curiousTiltEnergy * 0.38) or 0)
  local boopR = ((state.earBoopSide == 1) and (state.earBoopEnergy * 0.48) or 0) + ((state.curiousTiltDir == 1) and (state.curiousTiltEnergy * 0.38) or 0)

  stepSpring(earLBase.pitch, 0.08 + earAccelPitch + earHeadInertia + earWalkBounce - math.abs(twitchL) * 0.35 + patFoldP - boopL * 0.4, 115 * kMul, 10.5 * dMul, dt, -0.78, 0.58)
  stepSpring(earLBase.yaw, -0.08 + earTurnYaw * 0.45 + windWave * 0.06 + (state.earListenYawL or 0) + envEarScanY, 95 * kMul, 10 * dMul, dt, -0.48, 0.48)
  stepSpring(earLBase.roll, 0.24 + earTurnRoll + earGravity + twitchL + patFoldR + boopL + wetEarFlop + math.max(0, -vel.y * 0.03), 108 * kMul, 9.8 * dMul, dt, -0.25, 0.95)
  stepSpring(earLTip.pitch, 0.06 + earAccelPitch * 0.65 + patFoldP * 0.4 + earLBase.pitch.currVel * 0.035, 82 * kMul, 7.8 * dMul, dt, -0.75, 0.65)
  stepSpring(earLTip.roll, 0.08 + earGravity * 0.7 + twitchL * 0.6 + patFoldR * 0.35 + boopL * 0.5 + earLBase.roll.currVel * 0.035, 82 * kMul, 7.8 * dMul, dt, -0.45, 0.78)

  stepSpring(earRBase.pitch, 0.08 + earAccelPitch + earHeadInertia + earWalkBounce - math.abs(twitchR) * 0.35 + patFoldP - boopR * 0.4, 115 * kMul, 10.5 * dMul, dt, -0.78, 0.58)
  stepSpring(earRBase.yaw, 0.08 + earTurnYaw * 0.45 + windWave * 0.06 + (state.earListenYawR or 0) - envEarScanY, 95 * kMul, 10 * dMul, dt, -0.48, 0.48)
  stepSpring(earRBase.roll, -0.24 + earTurnRoll - earGravity - twitchR - patFoldR - boopR + wetEarFlop - math.max(0, -vel.y * 0.03), 108 * kMul, 9.8 * dMul, dt, -0.95, 0.25)
  stepSpring(earRTip.pitch, 0.06 + earAccelPitch * 0.65 + patFoldP * 0.4 + earRBase.pitch.currVel * 0.035, 82 * kMul, 7.8 * dMul, dt, -0.75, 0.65)
  stepSpring(earRTip.roll, -0.08 - earGravity * 0.7 - twitchR * 0.6 - patFoldR * 0.35 - boopR * 0.5 + earRBase.roll.currVel * 0.035, 82 * kMul, 7.8 * dMul, dt, -0.78, 0.45)

  -- Glowing Voxel Antennae (exact 1:1 Web inertia: trails opposite camera turn & strafe!)
  local antDrag = clamp(-localFwdVel * 0.095 - localFwdAcc * 0.022 - vel.y * 0.068 + math.sin(t * 2.7) * 0.045, -0.82, 0.75)
  local antWhip = clamp(worldHeadYawRate * 0.095 + localLeftVel * 0.07 + windWave * 0.16, -0.78, 0.78)
  local antWalk = grounded and (math.sin(state.walkPhase * 2 - 0.6) * state.walkStrength * 0.14) or 0

  stepSpring(antLBase.pitch, -0.16 + antDrag + antWalk, 62 * kMul, 5.4 * dMul, dt, -1.05, 0.95)
  stepSpring(antLBase.roll, 0.28 + antWhip + math.sin(t * 2.1) * 0.04, 60 * kMul, 5.2 * dMul, dt, -0.85, 1.15)
  stepSpring(antLTip.pitch, -0.22 + antDrag * 0.75 + (CONFIG.mode == "new" and antLBase.pitch.currVel * 0.065 or 0), 46 * kMul, 4.1 * dMul, dt, -1.1, 1.05)
  stepSpring(antLTip.roll, 0.16 + antWhip * 0.7 + (CONFIG.mode == "new" and antLBase.roll.currVel * 0.06 or 0), 46 * kMul, 4.1 * dMul, dt, -0.95, 1.05)

  stepSpring(antRBase.pitch, -0.16 + antDrag + antWalk * 0.95, 62 * kMul, 5.4 * dMul, dt, -1.05, 0.95)
  stepSpring(antRBase.roll, -0.28 + antWhip - math.sin(t * 2.1 + 0.7) * 0.04, 60 * kMul, 5.2 * dMul, dt, -1.15, 0.85)
  stepSpring(antRTip.pitch, -0.22 + antDrag * 0.75 + (CONFIG.mode == "new" and antRBase.pitch.currVel * 0.065 or 0), 46 * kMul, 4.1 * dMul, dt, -1.1, 1.05)
  stepSpring(antRTip.roll, -0.16 + antWhip * 0.7 + (CONFIG.mode == "new" and antRBase.roll.currVel * 0.06 or 0), 46 * kMul, 4.1 * dMul, dt, -1.05, 0.95)

  -- Cheek fluff, bangs & chest ruff (exact 1:1 Web bounce + world camera turn inertia)
  local fluffBounce = clamp(-vel.y * 0.035 + (grounded and math.sin(state.walkPhase * 2 - 0.25) * state.walkStrength * 0.065 or 0), -0.28, 0.28)
  local fluffSpin = clamp(worldHeadYawRate * 0.032 + windWave * 0.05, -0.24, 0.24)
  stepSpring(cheekFluffL.roll, fluffBounce + fluffSpin, 135 * kMul, 11.5 * dMul, dt, -0.32, 0.32)
  stepSpring(cheekFluffR.roll, -fluffBounce + fluffSpin, 135 * kMul, 11.5 * dMul, dt, -0.32, 0.32)
  stepSpring(bangsFluff.pitch, clamp(-localFwdVel * 0.025 + fluffBounce * 0.85, -0.25, 0.25), 130 * kMul, 11 * dMul, dt, -0.3, 0.3)
  stepSpring(bangsFluff.roll, fluffSpin * 0.85, 130 * kMul, 11 * dMul, dt, -0.25, 0.25)
  stepSpring(chestFluff.pitch, fluffBounce * 1.1 - localFwdVel * 0.02, 125 * kMul, 10.8 * dMul, dt, -0.3, 0.35)

  -- Fitted Custom Cape spring physics (billows backward on sprint/jump & trails opposite turn/strafe!)
  local capeTargetP = 0.28 + clamp(math.max(0, localFwdVel) * 0.145 + math.abs(localLeftVel) * 0.06, 0, 0.78)
    + (grounded and (math.abs(math.sin(state.walkPhase)) * state.walkStrength * 0.09) or clamp(0.28 - vel.y * 0.06, 0.08, 0.65))
    + crouch * 0.24 + math.sin(t * 2.1) * 0.045 + math.abs(windWave) * 0.1
  local capeTargetR = clamp(state.yawRate * 0.065 - localLeftVel * 0.055 + windWave * 0.09, -0.42, 0.42)
  stepSpring(capePitchSpring, capeTargetP, 58 * kMul, 7.6 * dMul, dt, 0.14, 1.38)
  stepSpring(capeRollSpring, capeTargetR, 54 * kMul, 7.2 * dMul, dt, -0.45, 0.45)

  -- Dedicated Cloth Pendulums: Choker bow tails, ribbons & outfit hem (exact 1:1 with Web figuraPhysics.ts!)
  local ribBreeze = math.sin(t * 3.1 + 0.6) * (0.045 + windMul * 0.085) + math.cos(t * 5.4) * (0.02 + windMul * 0.04)
  local ribLift = (grounded and 0 or clamp(-vel.y * 0.045, -0.22, 0.42)) + state.emoteBlend * 0.08
  stepSpring(ribbonSwag.pitch, clamp(-localFwdVel * 0.055 - localFwdAcc * 0.018 + ribLift + math.abs(ribBreeze) * 0.6, -0.42, 0.72), 54 * kMul, 5.2 * dMul, dt, -0.48, 0.78)
  stepSpring(ribbonSwag.yaw, clamp(-state.yawRate * 0.075 + localLeftVel * 0.045 + ribBreeze * 1.35, -0.55, 0.55), 50 * kMul, 4.9 * dMul, dt, -0.62, 0.62)
  stepSpring(ribbonSwag.roll, clamp(-localLeftAcc * 0.022 - localLeftVel * 0.018 - state.yawRate * 0.068 + ribBreeze * 1.1 + math.sin(state.walkPhase) * state.walkStrength * 0.06, -0.52, 0.52), 52 * kMul, 5.1 * dMul, dt, -0.58, 0.58)

  local hemStep = grounded and (math.abs(math.sin(state.walkPhase)) * state.walkStrength * 0.095) or 0.14
  stepSpring(skirtHem.pitch, clamp(-localFwdVel * 0.036 + hemStep, -0.32, 0.46), 68 * kMul, 6.8 * dMul, dt, -0.36, 0.52)
  stepSpring(skirtHem.yaw, clamp(-state.yawRate * 0.052 + ribBreeze * 0.55, -0.38, 0.38), 64 * kMul, 6.4 * dMul, dt, -0.42, 0.42)
  stepSpring(skirtHem.roll, clamp(-localLeftAcc * 0.016 - localLeftVel * 0.014 - state.yawRate * 0.048 + math.sin(state.walkPhase) * state.walkStrength * 0.055 + ribBreeze * 0.45, -0.36, 0.36), 66 * kMul, 6.6 * dMul, dt, -0.42, 0.42)
end

local function computeEmotePose(emTime, emBlend, clockT, shyE, cheerE, sleepyE, walkS, handsBusy)
  local b = emBlend or state.emoteBlend
  local armB = b
  local t = emTime or state.emoteTime
  local ct = clockT or state.time
  local em = (state.activeEmote ~= "none") and state.activeEmote or state.renderEmote
  local pelvisY = 0
  local torsoP, torsoY, torsoR = 0, 0, 0
  local armLP, armLY, armLR = 0, 0, 0
  local armRP, armRY, armRR = 0, 0, 0
  local legLP, legLY, legLR = 0, 0, 0
  local legRP, legRY, legRR = 0, 0, 0
  local headP, headY, headR = 0, 0, 0
  local spinYawDeg = 0
  local hairFloat = 0

  -- Chibi-calibrated outward clearance (armL=B.armR, armR=B.armL): raised arms keep roll <= -0.84 / >= +0.84 & yaw outward so hands NEVER clip chibi head!
  if b > 0.005 then
    if em == "wave" then
      local waveOsc = math.sin(t * 10.6)
      local bounce = math.pow(math.abs(math.sin(t * 5.3)), 0.75)
      local sway = math.sin(t * 5.3)
      pelvisY = bounce * 0.052 * b
      torsoP = (-0.08 - bounce * 0.04) * b
      torsoY = (0.18 - sway * 0.06) * b
      torsoR = (0.14 + waveOsc * 0.045) * b
      armLP = (-2.04 + bounce * 0.12) * b
      armLY = -0.26 * b
      armLR = (-1.06 + waveOsc * 0.22) * b
      armRP = (-0.22 + bounce * 0.10) * b
      armRY = 0.12 * b
      armRR = (0.38 + bounce * 0.10) * b
      legLP = (-0.10 - bounce * 0.08) * b
      legRP = (0.08 + bounce * 0.06) * b
      headR = (0.20 + waveOsc * 0.055) * b
      headP = (-0.09 + bounce * 0.045) * b
      headY = -0.14 * b
    elseif em == "fox_spin" then
      local env = math.sin(clamp(t / 2.2, 0, 1) * math.pi)
      spinYawDeg = t * 520 * env
      armLP = -0.34 * b; armLY = -0.22 * b
      armRP = -0.34 * b; armRY = 0.22 * b
      armLR = -1.24 * b
      armRR = 1.24 * b
      hairFloat = 0.78 * b
    elseif em == "happy_hop" then
      local cheer = math.pow(math.abs(math.sin(t * 7.2)), 0.72)
      local sway = math.sin(t * 7.2)
      local kick = math.sin(t * 14.4)
      pelvisY = cheer * 0.25 * b
      torsoP = (-0.14 - cheer * 0.10) * b
      torsoY = -sway * 0.16 * b
      torsoR = sway * 0.17 * b
      armLP = (-1.92 - cheer * 0.24) * b; armLY = -0.26 * b
      armRP = (-1.92 - cheer * 0.24) * b; armRY = 0.26 * b
      armLR = (-0.98 - cheer * 0.22) * b
      armRR = (0.98 + cheer * 0.22) * b
      legLP = (0.20 - cheer * 0.36 + kick * 0.12) * b; legLR = (-0.16 - cheer * 0.08) * b
      legRP = (0.20 - cheer * 0.36 - kick * 0.12) * b; legRR = (0.16 + cheer * 0.08) * b
      headP = (-0.15 - cheer * 0.10) * b
      headY = sway * 0.16 * b
      headR = sway * 0.15 * b
    elseif em == "star_cast" then
      pelvisY = (0.28 + math.sin(t * 3.4) * 0.05) * b
      armLP = (-1.04 + math.sin(t * 3.2) * 0.18) * b; armLY = -0.24 * b
      armRP = (-1.04 - math.sin(t * 3.2) * 0.18) * b; armRY = 0.24 * b
      armLR = (-0.96 - math.cos(t * 3.2) * 0.12) * b
      armRR = (0.96 + math.cos(t * 3.2) * 0.12) * b
      headP = -0.18 * b
      hairFloat = 0.95 * b
    elseif em == "sit_wag" then
      local sway = math.sin(t * 2.1)
      local bob = math.abs(math.sin(t * 4.2)) * 0.022
      local footKick = math.sin(t * 4.2) * 0.13
      pelvisY = (-0.30 + bob) * b
      torsoP = (0.12 + math.sin(t * 4.2) * 0.045) * b
      torsoY = sway * 0.14 * b
      torsoR = sway * 0.095 * b
      legLP = (-1.36 + footKick) * b; legLY = -0.24 * b; legLR = -0.15 * b
      legRP = (-1.36 - footKick) * b; legRY = 0.24 * b; legRR = 0.15 * b
      armLP = (-0.42 + math.sin(t * 4.2) * 0.08) * b; armLY = -0.06 * b; armLR = (-0.34 - bob * 1.4) * b
      armRP = (-0.42 - math.sin(t * 4.2) * 0.08) * b; armRY = 0.06 * b; armRR = (0.34 + bob * 1.4) * b
      headP = (0.04 + math.sin(t * 4.2) * 0.055) * b
      headY = math.sin(t * 1.65) * 0.24 * b
      headR = sway * 0.16 * b
    end
  elseif (cheerE or 0) > 0.02 then
    local e = cheerE
    local pump = math.sin(ct * 13.5)
    local hopBounce = math.pow(math.abs(math.sin(ct * 7.4)), 0.72)
    b = math.max(b, e * 0.92)
    armB = b
    pelvisY = hopBounce * 0.16 * e
    torsoP = (-0.16 - hopBounce * 0.07) * e
    torsoY = pump * 0.14 * e
    torsoR = pump * 0.15 * e
    armLP = (-1.94 + pump * 0.20) * e; armLY = -0.26 * e; armLR = (-0.98 - math.max(0, pump) * 0.18) * e
    armRP = (-1.94 - pump * 0.20) * e; armRY = 0.26 * e; armRR = (0.98 + math.max(0, -pump) * 0.18) * e
  elseif (shyE or 0) > 0.02 then
    local e = shyE
    local fidget = math.sin(ct * 5.0)
    local shyBob = math.abs(math.sin(ct * 5.0))
    b = math.max(b, e * 0.80)
    armB = b
    pelvisY = (-0.032 + shyBob * 0.018) * e
    torsoP = 0.14 * e; torsoY = (0.16 + fidget * 0.08) * e; torsoR = (-0.09 + fidget * 0.07) * e
    armLP = (-0.82 + fidget * 0.07) * e; armLY = 0.28 * e; armLR = -0.20 * e
    armRP = (-0.82 - fidget * 0.07) * e; armRY = -0.28 * e; armRR = 0.20 * e
  elseif (sleepyE or 0) > 0.25 then
    local e = math.sin(clamp((sleepyE - 0.25) / 0.75, 0, 1) * math.pi)
    b = math.max(b, e * 0.86)
    armB = b
    pelvisY = 0.034 * e
    torsoP = -0.24 * e; torsoR = math.sin(ct * 2.8) * 0.08 * e
    armLP = -1.86 * e; armLY = -0.24 * e; armLR = -1.04 * e
    armRP = -1.86 * e; armRY = 0.24 * e; armRR = 1.04 * e
  elseif (state.sneezeTimer or 0) > 0.05 then
    local wind = (state.sneezeTimer > 0.78) and clamp((1.15 - state.sneezeTimer) / 0.37, 0, 1) or 0
    local burst = (state.sneezeTimer <= 0.78) and math.sin(clamp((state.sneezeTimer - 0.12) / 0.66, 0, 1) * math.pi) or 0
    local e = math.max(wind, burst)
    b = math.max(b, e * 0.86)
    armB = b
    pelvisY = wind * 0.045 - burst * 0.082
    torsoP = -0.24 * wind + 0.38 * burst
    armLP = -0.92 * wind - 0.42 * burst; armLY = -0.14 * wind; armLR = -0.76 * wind - 0.88 * burst
    armRP = -0.92 * wind - 0.42 * burst; armRY = 0.14 * wind; armRR = 0.76 * wind + 0.88 * burst
  elseif (state.eatTreatEnergy or 0) > 0.04 then
    local e = clamp(state.eatTreatEnergy, 0, 1)
    local crunch = math.abs(math.sin(ct * 11.5))
    b = math.max(b, e * 0.72)
    armB = b
    pelvisY = crunch * 0.042 * e
    torsoP = (0.06 - crunch * 0.06) * e; torsoR = math.sin(ct * 5.8) * 0.08 * e
    armLP = (-0.78 - crunch * 0.14) * e; armLY = 0.24 * e; armLR = -0.26 * e
    armRP = (-0.78 - crunch * 0.14) * e; armRY = -0.24 * e; armRR = 0.26 * e
  elseif (state.headPatEnergy or 0) > 0.04 then
    local e = clamp(state.headPatEnergy, 0, 1)
    local purr = math.sin(ct * 7.2)
    b = math.max(b, e * 0.62)
    armB = b
    pelvisY = (-0.032 + math.abs(purr) * 0.018) * e
    torsoP = 0.07 * e; torsoR = (0.09 + purr * 0.06) * e
    armLP = (-0.48 + purr * 0.08) * e; armLY = 0.14 * e; armLR = (-0.28 - math.abs(purr) * 0.06) * e
    armRP = (-0.48 - purr * 0.08) * e; armRY = -0.14 * e; armRR = (0.28 + math.abs(purr) * 0.06) * e
  elseif CONFIG.envReactions then
    -- Distinct per-state environment & vitals character animations (yields gracefully when walking or wielding items!)
    local ev = state.env
    local walkYield = clamp(1 - (walkS or 0) * 0.58, 0.28, 1.0)
    local armYield = (handsBusy and 0.18 or 1.0) * walkYield
    local envLowHp = math.max(state.lowHpFactor or 0, ev.critHp or 0)

    if (ev.onFire or 0) > 0.20 then
      local e = clamp(ev.onFire, 0, 1) * armYield
      local flail = math.sin(ct * 19.0)
      armB = e * 0.92
      pelvisY = math.abs(math.sin(ct * 11.5)) * 0.075 * e
      torsoP = -0.06 * e; torsoR = flail * 0.14 * e
      armLP = (-1.92 + flail * 0.42) * e; armLY = -0.22 * e; armLR = (-0.98 + flail * 0.18) * e
      armRP = (-1.92 - flail * 0.42) * e; armRY = 0.22 * e; armRR = (0.98 + flail * 0.18) * e
      headR = flail * 0.16 * e; headP = -0.14 * e
    elseif (ev.danger or 0) > 0.20 then
      -- Combat-ready defensive crouch + raised alert guard fists
      local e = clamp(ev.danger, 0, 1) * armYield
      local tense = math.sin(ct * 7.5) * 0.04
      armB = e * 0.88
      pelvisY = (-0.06 + math.sin(ct * 5.2) * 0.014) * e
      torsoP = 0.18 * e; torsoY = -0.22 * e
      armLP = (-1.18 + tense) * e; armLY = 0.22 * e; armLR = -0.32 * e
      armRP = (-1.42 - tense) * e; armRY = -0.28 * e; armRR = 0.28 * e
      headP = -0.08 * e; headY = (0.16 + math.sin(ct * 3.8) * 0.08) * e
    elseif envLowHp > 0.20 then
      -- Exhausted low-HP stance: clutching chest/side + heavy laboured breathing
      local e = clamp(envLowHp, 0, 1) * armYield
      local breath = math.sin(ct * 3.2)
      armB = e * 0.84
      pelvisY = (-0.045 + breath * 0.016) * e
      torsoP = (0.20 + breath * 0.045) * e; torsoR = -0.09 * e
      armLP = (-0.98 + breath * 0.06) * e; armLY = 0.44 * e; armLR = 0.16 * e
      armRP = (-0.28 + breath * 0.04) * e; armRR = 0.24 * e
      headP = (0.16 + breath * 0.04) * e; headR = -0.10 * e
    elseif (ev.hungry or 0) > 0.20 then
      -- Hungry: clutching tummy with both paws + periodic stomach-rumble hunch
      local e = clamp(ev.hungry, 0, 1) * armYield
      local rumble = math.pow(math.max(0, math.sin(ct * 2.4)), 3)
      armB = e * 0.85
      pelvisY = (-0.03 - rumble * 0.024) * e
      torsoP = (0.15 + rumble * 0.12) * e
      armLP = (-0.72 - rumble * 0.12) * e; armLY = 0.42 * e; armLR = 0.14 * e
      armRP = (-0.72 - rumble * 0.12) * e; armRY = -0.42 * e; armRR = -0.14 * e
      headP = (0.12 + rumble * 0.10) * e; headR = math.sin(ct * 2.1) * 0.08 * e
    elseif (ev.storm or 0) > 0.20 then
      -- Storm: leaning into gale wind + wide outward braced arms (never blocking chibi face!)
      local e = clamp(ev.storm, 0, 1) * armYield
      local gust = math.sin(ct * 3.1) * 0.6 + math.sin(ct * 7.8) * 0.4
      armB = e * 0.88
      pelvisY = -0.045 * e
      torsoP = (0.18 + gust * 0.045) * e; torsoR = (0.10 + gust * 0.065) * e
      armLP = (-1.42 + gust * 0.10) * e; armLY = -0.14 * e; armLR = -0.82 * e
      armRP = (-1.26 - gust * 0.08) * e; armRY = 0.14 * e; armRR = 0.82 * e
      headP = 0.14 * e; headR = (-0.16 - gust * 0.06) * e
    elseif (ev.rain or 0) > 0.20 then
      -- Rain: left paw held wide beside brow (zero face overlap!) + right paw feeling raindrops
      local e = clamp(ev.rain, 0, 1) * armYield
      local tap = math.sin(ct * 3.8) * 0.07
      armB = e * 0.82
      torsoR = 0.05 * e
      armLP = -1.78 * e; armLY = -0.18 * e; armLR = -0.86 * e
      armRP = (-0.82 + tap) * e; armRY = -0.16 * e; armRR = 0.42 * e
      headP = (-0.12 + math.sin(ct * 2.2) * 0.04) * e; headR = 0.10 * e
    elseif (ev.cold or 0) > 0.20 then
      -- Freezing: arms wrapped across chest safely below chibi chin + rapid tremor bursts
      local e = clamp(ev.cold, 0, 1) * armYield
      local burst = 0.45 + 0.55 * math.pow(math.max(0, math.sin(ct * 1.9)), 2)
      local tremor = math.sin(ct * 30.0) * 0.055 * burst
      armB = e * 0.88
      pelvisY = (-0.025 + math.abs(tremor) * 0.16) * e
      torsoP = 0.12 * e; torsoR = tremor * 0.7 * e
      armLP = (-0.90 + tremor) * e; armLY = 0.42 * e; armLR = -0.08 * e
      armRP = (-0.90 - tremor) * e; armRY = -0.42 * e; armRR = 0.08 * e
      headP = 0.10 * e; headR = tremor * 0.9 * e
    elseif (ev.heat or 0) > 0.20 then
      -- Heatwave: rhythmic hand-fanning cleanly beside chibi cheek (never clipping face!)
      local e = clamp(ev.heat, 0, 1) * armYield
      local fan = math.sin(ct * 8.6)
      armB = e * 0.82
      pelvisY = (-0.02 + math.sin(ct * 1.8) * 0.012) * e
      torsoP = -0.05 * e; torsoR = -0.05 * e
      armLP = (-1.48 + fan * 0.22) * e; armLY = -0.14 * e; armLR = (-0.86 + fan * 0.14) * e
      armRP = -0.12 * e; armRR = 0.28 * e
      headP = (-0.08 + math.sin(ct * 1.8) * 0.04) * e; headR = (0.09 + fan * 0.03) * e
    elseif (ev.dark or 0) > 0.20 then
      -- Darkness: cautious guard arms + deliberate left-right scanning
      local e = clamp(ev.dark, 0, 1) * armYield
      local scan = math.sin(ct * 1.45)
      armB = e * 0.72
      torsoY = scan * 0.16 * e; torsoP = 0.08 * e
      armLP = -0.68 * e; armLY = 0.14 * e; armLR = -0.20 * e
      armRP = -0.58 * e; armRY = -0.14 * e; armRR = 0.20 * e
      headY = scan * 0.24 * e; headP = -0.04 * e
    end
  end

  return {
    blend = b, armBlend = armB, pelvisY = pelvisY, spinYawDeg = spinYawDeg, hairFloat = hairFloat,
    torsoP = torsoP, torsoY = torsoY, torsoR = torsoR,
    armLP = armLP, armLY = armLY, armLR = armLR,
    armRP = armRP, armRY = armRY, armRR = armRR,
    legLP = legLP, legLY = legLY, legLR = legLR,
    legRP = legRP, legRY = legRY, legRR = legRR,
    headP = headP, headY = headY, headR = headR,
  }
end

-- Main 20 TPS physics & state tick (all values snapshotted into state.prev for silky 60-240 FPS rendering!)
function events.tick()
  if not player:isLoaded() then return end
  local dt = 0.05
  local pv = state.prev
  pv.time = state.time
  pv.walkPhase = state.walkPhase
  pv.walkStrength = state.walkStrength
  pv.crouchAmount = state.crouchAmount
  pv.airBlend = state.airBlend
  pv.emoteTime = state.emoteTime
  pv.emoteBlend = state.emoteBlend
  pv.blinkProgress = state.blinkProgress
  pv.headPat = state.headPatEnergy
  pv.tailPoke = state.tailPokeEnergy
  pv.earBoop = state.earBoopEnergy
  pv.sneezeTimer = state.sneezeTimer
  pv.wetShake = state.wetShakeEnergy
  pv.hurtFlinch = state.hurtFlinchEnergy
  pv.eatTreat = state.eatTreatEnergy
  pv.sleepyYawn = state.sleepyYawnEnergy
  pv.shyBlush = state.shyBlushEnergy
  pv.victoryCheer = state.victoryCheerEnergy
  pv.curiousTilt = state.curiousTiltEnergy
  pv.curiousTiltPos = state.curiousTiltPos
  pv.elytraBlend = state.elytraBlend
  pv.elytraBank = state.elytraBank
  pv.swimBlend = state.swimBlend
  pv.rideBlend = state.rideBlend
  pv.crawlBlend = state.crawlBlend
  pv.sitStairBlend = state.sitStairBlend
  pv.sleepBlend = state.sleepBlend
  pv.uiInvBlend = state.social.uiInvBlend
  pv.uiChatBlend = state.social.uiChatBlend
  pv.socialYaw = state.social.lookYaw
  pv.socialPitch = state.social.lookPitch
  pv.velY = state.currVelY
  pv.horizSpeed = state.horizSpeed

  state.time = state.time + dt
  state.tickCount = state.tickCount + 1

  local rawVel = player:getVelocity() * 20
  local grounded = player:isOnGround()
  -- Zero Minecraft's residual grounded gravity/step micro-noise so resting tail/ears match Web Preview's vel.y = 0!
  local cleanVy = grounded and (math.abs(rawVel.y) < 0.35 and 0 or clamp(rawVel.y, -2.5, 2.5)) or rawVel.y
  local vel = vec(rawVel.x, cleanVy, rawVel.z)
  state.currVelY = vel.y
  local crouch = player:isCrouching() and 1 or 0
  local bodyYawRad = player:getBodyYaw() * DEG2RAD
  local headRot = player:getRot()
  local headWorldYawRad = headRot.y * DEG2RAD
  local headPitch = clamp(headRot.x * DEG2RAD, -1.1, 1.1)

  if not state.initialized then
    state.prevVel = vel
    state.prevBodyYaw = bodyYawRad
    state.prevHeadWorldYaw = headWorldYawRad
    state.prevHeadPitch = headPitch
    state.wasGrounded = grounded
    state.initialized = true
  end

  -- Takeoff & Landing squash/stretch shockwaves + alternating jump leg side (works on held Spacebar hops too!)
  local didTakeoff = (not grounded) and ((state.wasGrounded and vel.y > 2.2) or (state.prevVel.y <= 0.6 and vel.y > 4.2))
  if didTakeoff then
    state.jumpLegSide = -(state.jumpLegSide or 1)
    squashSpring.currSolved = 1.13
    squashSpring.currVel = 1.4
    for i = 1, TAIL_COUNT do
      tailSprings[i].pitch.currVel = tailSprings[i].pitch.currVel - (1.6 + (i - 1) * 0.45)
    end
    earLBase.pitch.currVel = earLBase.pitch.currVel - 2.2
    earRBase.pitch.currVel = earRBase.pitch.currVel - 2.2
    antLBase.pitch.currVel = antLBase.pitch.currVel - 3.2
    antRBase.pitch.currVel = antRBase.pitch.currVel - 3.2
    local pPos = player:getPos()
    triggerShockwave(pPos, 0.28, 1.32, 0.48, false)
    spawnVfxBurst(pPos + vec(0, 0.12, 0), 6, nil, 1.8, 1.4, 2.4)
  elseif not state.wasGrounded and grounded and state.prevVel.y < -1.5 then
    local impact = clamp(-state.prevVel.y / 9.5, 0.2, 1.0)
    squashSpring.currSolved = 1.0 - impact * 0.16
    squashSpring.currVel = -impact * 1.9
    for i = 1, TAIL_COUNT do
      tailSprings[i].pitch.currVel = tailSprings[i].pitch.currVel + impact * (2.6 + (i - 1) * 0.7)
    end
    earLBase.pitch.currVel = earLBase.pitch.currVel + impact * 3.2
    earRBase.pitch.currVel = earRBase.pitch.currVel + impact * 3.2
    antLBase.pitch.currVel = antLBase.pitch.currVel + impact * 4.5
    antRBase.pitch.currVel = antRBase.pitch.currVel + impact * 4.5
    local pPos = player:getPos()
    triggerShockwave(pPos, 0.30, 1.38 + impact * 0.62, 0.54, false)
    VFX.emitTerrainFootstep(pPos, true, true, (player.isInRain and player:isInRain()) or false, (player.isInWater and player:isInWater()) or false)
  end
  state.wasGrounded = grounded

  -- Acceleration & angular velocity estimation
  local rawAcc = (vel - state.prevVel) / dt
  local aBlend = 1 - math.exp(-14 * dt)
  state.accel = vec(
    state.accel.x + (clamp(rawAcc.x, -25, 25) - state.accel.x) * aBlend,
    state.accel.y + (clamp(rawAcc.y, -30, 30) - state.accel.y) * aBlend,
    state.accel.z + (clamp(rawAcc.z, -25, 25) - state.accel.z) * aBlend
  )
  state.prevVel = vel

  -- Negate Minecraft CW yaw deltas so turning LEFT => positive CCW+ rate, turning RIGHT => negative rate!
  -- Track world-space head yaw directly so body-catchup never creates fake backward recoil!
  local yawBlend = 1 - math.exp(-16 * dt)
  local headBlend = 1 - math.exp(-14 * dt)
  local rawYawRate = clamp(wrapAngleRad(state.prevBodyYaw - bodyYawRad) / dt, -14, 14)
  state.yawRate = state.yawRate + (rawYawRate - state.yawRate) * yawBlend
  state.prevBodyYaw = bodyYawRad

  local rawWorldHeadYawRate = clamp(wrapAngleRad(state.prevHeadWorldYaw - headWorldYawRad) / dt, -14, 14)
  local rawHeadPitchRate = clamp((headPitch - state.prevHeadPitch) / dt, -14, 14)
  state.headYawRate = state.headYawRate + (rawWorldHeadYawRate - state.headYawRate) * headBlend
  state.headPitchRate = state.headPitchRate + (rawHeadPitchRate - state.headPitchRate) * headBlend
  state.prevHeadWorldYaw = headWorldYawRad
  state.prevHeadPitch = headPitch

  local horizSpeed = math.sqrt(vel.x * vel.x + vel.z * vel.z)
  state.horizSpeed = horizSpeed
  local targetWalk = clamp(horizSpeed / 3.8, 0, 1.35)
  state.walkStrength = state.walkStrength + (targetWalk - state.walkStrength) * (1 - math.exp(-11 * dt))
  if grounded then
    state.walkPhase = state.walkPhase + dt * (2.6 + horizSpeed * 2.45) * clamp(horizSpeed * 0.9, 0, 1)
    local curSin = math.sin(state.walkPhase)
    if state.stepTerrainCd > 0 then state.stepTerrainCd = math.max(0, state.stepTerrainCd - dt) end
    local crossed = (state.prevWalkSin <= 0 and curSin > 0) or (state.prevWalkSin >= 0 and curSin < 0)
    if crossed and state.stepTerrainCd <= 0 and state.walkStrength > 0.25 and state.sleepBlend < 0.2 and state.sitStairBlend < 0.2 then
      state.stepTerrainCd = 0.20
      VFX.emitTerrainFootstep(player:getPos(), false, state.walkStrength >= 0.85, (player.isInRain and player:isInRain()) or false, (player.isInWater and player:isInWater()) or false)
    end
    state.prevWalkSin = curSin
  else
    state.walkPhase = state.walkPhase + dt * 1.4
  end
  state.crouchAmount = state.crouchAmount + (crouch - state.crouchAmount) * (1 - math.exp(-12 * dt))
  state.airBlend = state.airBlend + ((grounded and 0 or 1) - state.airBlend) * (1 - math.exp(-12 * dt))

  -- Cancel emote automatically if player walks away (keep renderEmote so blend glides out smoothly!)
  if state.activeEmote ~= "none" and horizSpeed > 0.6 then
    state.activeEmote = "none"
    state.emoteDuration = 0
  end

  if state.activeEmote ~= "none" then
    state.emoteTime = state.emoteTime + dt
    state.renderEmote = state.activeEmote
    if state.emoteDuration > 0 and state.emoteTime >= state.emoteDuration then
      state.activeEmote = "none"
      state.emoteDuration = 0
    end
  elseif state.renderEmote ~= "none" then
    state.emoteTime = state.emoteTime + dt * (0.25 + 0.75 * state.emoteBlend)
  end
  local targetEmoteBlend = 0
  if state.activeEmote ~= "none" then
    if state.emoteDuration > 0 then
      local rem = state.emoteDuration - state.emoteTime
      if rem < 0.42 then
        local u = clamp(rem / 0.42, 0, 1)
        targetEmoteBlend = u * u * (3 - 2 * u)
      else
        targetEmoteBlend = 1
      end
    else
      targetEmoteBlend = 1
    end
  end
  local emRate = (targetEmoteBlend > state.emoteBlend) and 14.5 or 8.2
  state.emoteBlend = state.emoteBlend + (targetEmoteBlend - state.emoteBlend) * (1 - math.exp(-emRate * dt))
  if state.activeEmote == "none" and state.emoteBlend < 0.004 then
    state.emoteBlend = 0
    state.renderEmote = "none"
    state.emoteTime = 0
  end

  if state.headPatEnergy > 0 then state.headPatEnergy = math.max(0, state.headPatEnergy - dt * 0.65) end
  if state.tailPokeEnergy > 0 then state.tailPokeEnergy = math.max(0, state.tailPokeEnergy - dt * 0.92) end
  if state.earBoopEnergy > 0 then state.earBoopEnergy = math.max(0, state.earBoopEnergy - dt * 1.25) end
  if state.wetShakeEnergy > 0 then state.wetShakeEnergy = math.max(0, state.wetShakeEnergy - dt * 0.85) end
  if state.hurtFlinchEnergy > 0 then state.hurtFlinchEnergy = math.max(0, state.hurtFlinchEnergy - dt * 1.15) end
  if state.eatTreatEnergy > 0 then state.eatTreatEnergy = math.max(0, state.eatTreatEnergy - dt * 0.58) end
  if state.sleepyYawnEnergy > 0 then state.sleepyYawnEnergy = math.max(0, state.sleepyYawnEnergy - dt * 0.42) end
  if state.shyBlushEnergy > 0 then state.shyBlushEnergy = math.max(0, state.shyBlushEnergy - dt * 0.52) end
  if state.victoryCheerEnergy > 0 then state.victoryCheerEnergy = math.max(0, state.victoryCheerEnergy - dt * 0.62) end
  if state.curiousTiltEnergy > 0 then state.curiousTiltEnergy = math.max(0, state.curiousTiltEnergy - dt * 0.68) end
  state.curiousTiltPos = state.curiousTiltPos + (state.curiousTiltEnergy * state.curiousTiltDir - state.curiousTiltPos) * (1 - math.exp(-10 * dt))
  if state.crouchTapTimer > 0 then state.crouchTapTimer = math.max(0, state.crouchTapTimer - dt) end
  if state.greetCooldown > 0 then state.greetCooldown = math.max(0, state.greetCooldown - dt) end
  if state.elytraBoostCooldown > 0 then state.elytraBoostCooldown = math.max(0, state.elytraBoostCooldown - dt) end
  if PAT.inCd > 0 then PAT.inCd = math.max(0, PAT.inCd - dt) end
  if PAT.outCd > 0 then PAT.outCd = math.max(0, PAT.outCd - dt) end

  -- Two-stage fox sneeze (0.35s inhale wind-up -> explosive forward ACHOO + snow puff!)
  if state.sneezeTimer > 0 then
    local prevSn = state.sneezeTimer
    state.sneezeTimer = math.max(0, state.sneezeTimer - dt)
    if (not state.sneezeFired) and prevSn >= 0.80 and state.sneezeTimer < 0.80 then
      state.sneezeFired = true
      state.forceSolve = true
      squashSpring.currSolved = 0.88
      squashSpring.currVel = squashSpring.currVel - 2.4
      bodyPitchSpring.currVel = bodyPitchSpring.currVel + 4.6
      earLBase.pitch.currVel = earLBase.pitch.currVel + 5.4
      earRBase.pitch.currVel = earRBase.pitch.currVel + 5.4
      antLBase.pitch.currVel = antLBase.pitch.currVel + 6.2
      antRBase.pitch.currVel = antRBase.pitch.currVel + 6.2
      for i = 1, TAIL_COUNT do
        tailSprings[i].pitch.currVel = tailSprings[i].pitch.currVel + 3.2 + (i - 1) * 0.7
      end
      playCuteSound("minecraft:entity.fox.sniff", 0.28, 1.45)
      if CONFIG.vfxEnabled then
        local pPos = player:getPos()
        local lookDir = player:getLookDir()
        local mouthPos = pPos + vec(0, 1.38, 0) + lookDir * 0.35
        local snowCols = { vec(0.92, 0.98, 1.0), vec(1.0, 1.0, 1.0), vec(0.62, 0.89, 1.0) }
        for i = 1, 12 do
          local spd = 1.8 + math.random() * 1.9
          spawnWorldParticle(
            i % 3 == 0,
            mouthPos,
            vec(lookDir.x * spd + (math.random() - 0.5) * 1.4, lookDir.y * spd + 0.5 + math.random() * 0.9, lookDir.z * spd + (math.random() - 0.5) * 1.4),
            0.6 + math.random() * 0.45,
            0.9 + math.random() * 0.35,
            2.2,
            2.1,
            snowCols[(i % 3) + 1]
          )
        end
      end
    end
  end

  -- Automatic Live Minecraft Gameplay Reactions, Item-Use VFX & Full Elytra Flight Physics/Contrails!
  pcall(function()
    local pPos = player:getPos()
    local lookDir = player:getLookDir()
    local theme = getVfxTheme()
    local poseStr = player.getPose and player:getPose() or "STANDING"

    -- 1. Damage Flinch + Low-HP / Hunger / Air / Fire / Weather / Biome / Hostile Danger Sensing
    local hp = player.getHealth and player:getHealth() or 20
    local maxHp = player.getMaxHealth and player:getMaxHealth() or 20
    if maxHp < 1 then maxHp = 20 end
    if state.lastHealth >= 0 then
      if hp < state.lastHealth - 0.1 then
        applyReactionLocal("hurt_flinch")
      elseif hp > state.lastHealth + 2.5 then
        applyReactionLocal("eat_treat")
      end
    end
    state.lastHealth = hp
    local hpRatio = hp / maxHp
    local targetLowHp = (hp > 0 and hpRatio <= 0.45) and 1 or 0
    local targetCritHp = (hp > 0 and hpRatio <= 0.25) and 1 or 0
    state.lowHpFactor = state.lowHpFactor + (targetLowHp - state.lowHpFactor) * (1 - math.exp(-6 * dt))

    -- Environment, Weather & Survival Vitals update (updateEnvironmentAndVitals)
    local ev = state.env
    ev.hp = hp
    ev.maxHp = maxHp
    ev.food = (player.getFood and player:getFood()) or 20
    ev.air = (player.getAir and player:getAir()) or 300
    ev.maxAir = math.max(1, (player.getMaxAir and player:getMaxAir()) or 300)
    local isFire = ((player.isOnFire and player:isOnFire()) or (player.isInLava and player:isInLava())) and true or false
    local isFrozen = ((player.getFrozenTicks and player:getFrozenTicks()) or 0) > 0
    local inRain = (player.isInRain and player:isInRain()) and true or false
    local rainGrad = 0
    local thunderGrad = 0
    pcall(function()
      if world and world.getRainGradient then rainGrad = world.getRainGradient() or 0 end
      if world and world.getThunderGradient then thunderGrad = world.getThunderGradient() or 0 end
    end)

    -- Poll biome temperature & ambient light every 10 ticks (0.5s) to stay feather-light
    if state.tickCount % 10 == 1 then
      pcall(function()
        if world and world.getBiome then
          local bio = world.getBiome(pPos)
          if bio then
            local bTemp = (bio.getTemperature and bio:getTemperature()) or 0.7
            local bId = string.lower((bio.id or (bio.getID and bio:getID()) or ""))
            ev.isColdBiome = (bTemp <= 0.18) or (bId:find("snow") ~= nil) or (bId:find("ice") ~= nil) or (bId:find("frozen") ~= nil) or (bId:find("grove") ~= nil) or (bId:find("peaks") ~= nil)
            ev.isHotBiome = (bTemp >= 1.55) or (bId:find("desert") ~= nil) or (bId:find("badlands") ~= nil) or (bId:find("nether") ~= nil) or (bId:find("basalt") ~= nil) or (bId:find("crimson") ~= nil) or (bId:find("warped") ~= nil)
          end
        end
        if world and world.getLightLevel then
          local lvl = world.getLightLevel(pPos) or 15
          ev.isDark = (lvl <= 4)
        end
      end)
    end

    -- Scan nearby hostile mobs within 9 blocks every 12 ticks (0.6s)
    if state.tickCount % 12 == 2 then
      ev.hostileNear = false
      pcall(function()
        if world and world.getEntities then
          local ents = world.getEntities(pPos - vec(9, 5, 9), pPos + vec(9, 5, 9))
          if ents then
            for _, ent in ipairs(ents) do
              if ent and ent.getType then
                local et = string.lower(ent:getType() or "")
                if et:find("zombie") or et:find("skeleton") or et:find("creeper") or et:find("spider")
                  or et:find("enderman") or et:find("witch") or et:find("phantom") or et:find("pillager")
                  or et:find("vindicator") or et:find("ravager") or et:find("blaze") or et:find("ghast")
                  or et:find("warden") or et:find("hoglin") or et:find("wither") or et:find("drowned")
                  or et:find("husk") or et:find("stray") or et:find("guardian") or et:find("evoker")
                  or et:find("vex") or et:find("breeze") or et:find("bogged") then
                  ev.hostileNear = true
                  break
                end
              end
            end
          end
        end
      end)
    end

    local eAlpha = 1 - math.exp(-5.0 * dt)
    ev.critHp = ev.critHp + (targetCritHp - ev.critHp) * eAlpha
    ev.onFire = ev.onFire + ((isFire and 1 or 0) - ev.onFire) * (1 - math.exp(-10 * dt))
    ev.lowAir = ev.lowAir + (((ev.air < ev.maxAir * 0.45) and 1 or 0) - ev.lowAir) * eAlpha
    ev.hungry = ev.hungry + (((ev.food <= 10) and clamp((11 - ev.food) / 8, 0.35, 1) or 0) - ev.hungry) * eAlpha
    ev.danger = ev.danger + ((ev.hostileNear and 1 or 0) - ev.danger) * eAlpha
    ev.cold = ev.cold + (((isFrozen or ev.isColdBiome) and 1 or 0) - ev.cold) * eAlpha
    ev.heat = ev.heat + (((ev.isHotBiome and not ev.isColdBiome) and 1 or 0) - ev.heat) * eAlpha
    ev.rain = ev.rain + (((inRain or (rainGrad > 0.35 and not ev.isColdBiome)) and 1 or 0) - ev.rain) * eAlpha
    ev.storm = ev.storm + (((thunderGrad > 0.35 and (inRain or rainGrad > 0.35)) and 1 or 0) - ev.storm) * eAlpha
    ev.dark = ev.dark + ((ev.isDark and 1 or 0) - ev.dark) * eAlpha

    -- Automatic weather & temperature micro-reactions (icy mouth breath, freeze sneeze, shelter shake-off, fire sparks)
    if CONFIG.envReactions then
      if ev.freezeSneezeCd > 0 then ev.freezeSneezeCd = math.max(0, ev.freezeSneezeCd - dt) end
      if ev.thunderCd > 0 then ev.thunderCd = math.max(0, ev.thunderCd - dt) end
      if inRain then
        ev.rainTime = ev.rainTime + dt
      elseif ev.wasInRain and ev.rainTime >= 1.2 then
        applyReactionLocal("wet_shake")
        ev.rainTime = 0
      else
        ev.rainTime = 0
      end
      ev.wasInRain = inRain

      if isFrozen and ev.freezeSneezeCd <= 0 and state.sneezeTimer <= 0 then
        ev.freezeSneezeCd = 14.0
        applyReactionLocal("sneeze")
      end

      if ev.storm > 0.55 and ev.thunderCd <= 0 and state.hurtFlinchEnergy < 0.1 then
        ev.thunderCd = 12.5
        earLBase.pitch.currVel = earLBase.pitch.currVel - 3.2
        earRBase.pitch.currVel = earRBase.pitch.currVel - 3.2
      end

      -- Synchronized Winter Breath Vapor (peaks softly with chest breathing cycle in cold/snowy biomes or outdoor Noel mode!)
      local winterBreathOn = (ev.cold > 0.35) or (CONFIG.christmasOutfit and (ev.isColdBiome or ev.isDark or ev.rain > 0.25))
      state.breathPhase = (state.breathPhase + dt * (2.25 + ev.cold * 0.45 + state.walkStrength * 0.65)) % (math.pi * 2)
      local exhaleWave = math.sin(state.breathPhase)
      if winterBreathOn and (state.swimBlend < 0.25) then
        if exhaleWave > 0.72 and not state.breathEmitted then
          state.breathEmitted = true
          local mouthY = 1.24 - state.crouchAmount * 0.16 - state.sitStairBlend * 0.22 - state.sleepBlend * 0.65
          local mouthP = pPos + vec(0, mouthY, 0) + lookDir * 0.26
          for k = 1, 3 do
            spawnWorldParticle(
              false,
              mouthP + vec((math.random() - 0.5) * 0.06, (math.random() - 0.5) * 0.04, (math.random() - 0.5) * 0.06),
              vec(lookDir.x * (0.36 + k * 0.11), 0.20 + math.random() * 0.14, lookDir.z * (0.36 + k * 0.11)),
              0.78 + k * 0.08,
              0.46 + k * 0.10,
              -0.14,
              1.1,
              (k % 2 == 0) and vec(0.95, 0.98, 1.0) or vec(0.88, 0.95, 1.0)
            )
          end
        elseif exhaleWave < 0.15 then
          state.breathEmitted = false
        end
      else
        state.breathEmitted = false
      end

      if CONFIG.vfxEnabled and ev.onFire > 0.45 and state.tickCount % 3 == 0 then
        spawnWorldParticle(
          true,
          pPos + vec((math.random() - 0.5) * 0.45, 0.5 + math.random() * 0.9, (math.random() - 0.5) * 0.45),
          vec((math.random() - 0.5) * 0.8, 1.35 + math.random() * 0.8, (math.random() - 0.5) * 0.8),
          0.45,
          0.85,
          -0.25,
          2.2,
          (state.tickCount % 6 == 0) and vec(1.0, 0.86, 0.28) or vec(1.0, 0.36, 0.14)
        )
      end
    end

    -- 2. XP Level-Up -> Victory Cheer + Golden Celebration Shockwave!
    if player.getExperienceLevel then
      local xpLvl = player:getExperienceLevel()
      if state.lastXpLevel >= 0 and xpLvl > state.lastXpLevel then
        applyReactionLocal("victory_cheer")
      end
      state.lastXpLevel = xpLvl
    end

    -- 3. Automatic Wet-Fox Shake-Off when stepping out of water!
    local isWet = (player.isInWater and player:isInWater()) or (player.isWet and player:isWet()) or false
    if isWet then
      state.wetTime = state.wetTime + dt
    elseif state.wasWet and state.wetTime >= 0.45 then
      applyReactionLocal("wet_shake")
      state.wetTime = 0
    else
      state.wetTime = 0
    end
    state.wasWet = isWet

    -- 4. AFK Sleep & Sleepy Yawn (1:1 synced with Web: yawn at 12s -> curl sleep at 15s, or native Minecraft bed!)
    local isStationaryCalm = grounded and horizSpeed < 0.08 and math.abs(state.yawRate) < 0.2 and (crouch == 0) and (state.activeEmote == "none")
    if poseStr == "SLEEPING" then
      state.sleepyYawnEnergy = math.max(state.sleepyYawnEnergy, 0.35)
    elseif CONFIG.afkSleepEnabled and isStationaryCalm then
      state.afkTimer = state.afkTimer + dt
      if (not state.afkYawned) and state.afkTimer >= 12.0 then
        state.afkYawned = true
        applyReactionLocal("sleepy_yawn")
      end
    else
      state.afkTimer = 0
      state.afkYawned = false
    end

    -- 5. Full Item-Use VFX (Bow/Crossbow charge & shot, Shield barrier, Trident lightning, Potion bubbles, Food crumbs, Goat Horn ring, Enchanted glint)
    local mainStack = player.getHeldItem and player:getHeldItem(false)

    local isUsing = player.isUsingItem and player:isUsingItem() or false
    local actItem = isUsing and player.getActiveItem and player:getActiveItem() or nil
    local uAct = (actItem and actItem.getUseAction and actItem:getUseAction()) or "NONE"
    local handRPos = getBoneWorldPos(VFX.handR, pPos + vec(0, 1.18, 0) + lookDir * 0.35)
    local handLPos = getBoneWorldPos(VFX.handL, pPos + vec(0, 1.15, 0) + lookDir * 0.32)

    if isUsing and uAct ~= "NONE" then
      state.itemUseTicks = state.itemUseTicks + 1
      if CONFIG.vfxEnabled then
        if (uAct == "BOW" or uAct == "CROSSBOW") and state.tickCount % 2 == 0 then
          -- Converging energy charge motes spiraling onto bow tip!
          local a = state.time * 9.5 + math.random() * 1.5
          local rad = clamp(0.55 - state.itemUseTicks * 0.014, 0.16, 0.55)
          local offset = vec(math.cos(a) * rad, (math.random() - 0.5) * 0.28, math.sin(a) * rad)
          spawnWorldParticle(state.itemUseTicks > 12, handRPos + offset, offset * -2.6, 0.34, 0.85, 0, 1.5, state.itemUseTicks > 14 and vec(1.0, 0.88, 0.35) or theme.primary)
        elseif uAct == "BLOCK" and state.tickCount % 2 == 0 then
          -- Arcane glowing shield-barrier ring around LeftItemPivot!
          local a = state.time * 7.5 + (state.tickCount % 6) * 1.05
          local shieldPos = handLPos + lookDir * 0.25 + vec(math.cos(a) * 0.32, math.sin(a) * 0.32, math.sin(a) * 0.18)
          spawnWorldParticle(state.tickCount % 4 == 0, shieldPos, lookDir * 0.65, 0.32, 0.82, 0, 2.2, (state.tickCount % 4 == 0) and vec(1.0, 0.94, 0.55) or vec(0.35, 0.82, 1.0))
        elseif uAct == "SPEAR" and state.tickCount % 2 == 0 then
          -- Crackling ocean-lightning trident spiral charge!
          local a = state.time * 13.0
          local r = 0.28 + math.sin(state.time * 8) * 0.08
          spawnWorldParticle(true, handRPos + vec(math.cos(a) * r, (math.random() - 0.5) * 0.4, math.sin(a) * r), vec(-math.sin(a) * 1.4, 0.9, math.cos(a) * 1.4), 0.38, 0.95, 0, 1.8, (state.tickCount % 4 == 0) and vec(1.0, 1.0, 1.0) or vec(0.25, 0.92, 1.0))
        elseif uAct == "DRINK" and state.tickCount % 2 == 0 then
          -- Rising bubbly alchemy potion cubes!
          local potCols = { vec(0.20, 0.86, 0.62), vec(0.72, 0.42, 1.0), vec(0.42, 0.92, 1.0) }
          spawnWorldParticle(state.tickCount % 6 == 0, pPos + vec((math.random() - 0.5) * 0.32, 1.32, (math.random() - 0.5) * 0.32) + lookDir * 0.22, vec((math.random() - 0.5) * 0.6, 1.15, (math.random() - 0.5) * 0.6), 0.62, 0.84, -0.35, 1.5, potCols[(state.tickCount % 3) + 1])
        elseif uAct == "EAT" and state.tickCount % 5 == 0 then
          state.eatTreatEnergy = math.max(state.eatTreatEnergy, 0.85)
          spawnWorldParticle(true, pPos + vec((math.random() - 0.5) * 0.28, 1.38, (math.random() - 0.5) * 0.28) + lookDir * 0.2, vec((math.random() - 0.5) * 0.9, 1.1, (math.random() - 0.5) * 0.9), 0.6, 0.82, 2.6, 1.6, vec(1.0, 0.87, 0.35))
        elseif (uAct == "TOOT_HORN" or uAct == "SPYGLASS" or uAct == "BRUSH") and state.tickCount % 4 == 0 then
          if uAct == "TOOT_HORN" and state.itemUseTicks == 4 then
            triggerShockwave(pPos, 0.35, 2.2, 0.65, false)
          end
          spawnWorldParticle(true, handRPos + lookDir * 0.28, lookDir * 2.1 + vec(0, 0.4, 0), 0.55, 0.9, 0, 2.0, theme.primary)
        end
      end
    else
      -- On release of charged Bow/Crossbow/Trident/Potion -> crisp release burst!
      if state.itemUseTicks >= 6 and CONFIG.vfxEnabled then
        if state.wasUsingAction == "BOW" or state.wasUsingAction == "CROSSBOW" then
          for k = 1, 7 do
            spawnWorldParticle(k % 2 == 1, handRPos + lookDir * (k * 0.14), lookDir * (3.8 + k * 0.35) + vec((math.random() - 0.5) * 0.7, (math.random() - 0.5) * 0.5, (math.random() - 0.5) * 0.7), 0.42, 0.95, 0.5, 2.2, (k <= 3) and vec(1.0, 0.88, 0.35) or theme.primary)
          end
        elseif state.wasUsingAction == "SPEAR" then
          for k = 1, 8 do
            spawnWorldParticle(true, handRPos + lookDir * (k * 0.12), lookDir * 4.2 + vec((math.random() - 0.5) * 1.1, 0.4, (math.random() - 0.5) * 1.1), 0.48, 1.05, 0.6, 2.0, vec(0.28, 0.92, 1.0))
          end
        elseif state.wasUsingAction == "DRINK" and state.itemUseTicks >= 24 then
          spawnVfxBurst(pPos + vec(0, 1.25, 0), 8, nil, 1.5, 1.6, 1.2)
        end
      end
      state.itemUseTicks = 0
    end
    state.wasUsingAction = uAct

    -- Enchanted held-item subtle sparkle shimmer off RightItemPivot
    if CONFIG.vfxEnabled and mainStack and mainStack.hasGlint and mainStack:hasGlint() and state.tickCount % 7 == 0 then
      spawnWorldParticle(true, handRPos + vec((math.random() - 0.5) * 0.16, (math.random() - 0.5) * 0.16, (math.random() - 0.5) * 0.16), vec(0, 0.45, 0), 0.55, 0.72, -0.15, 1.8, theme.secondary)
    end

    -- 6. Double-Crouch Friendly Greeting (universal Minecraft hello!)
    local isCr = (crouch == 1)
    if isCr and not state.wasCrouching then
      if state.crouchTapTimer > 0 and state.greetCooldown <= 0 then
        state.headPatEnergy = math.max(state.headPatEnergy, 0.85)
        state.greetCooldown = 2.0
        state.crouchTapTimer = 0
        earLBase.pitch.currVel = earLBase.pitch.currVel + 2.2
        earRBase.pitch.currVel = earRBase.pitch.currVel + 2.2
        spawnVfxBurst(pPos + vec(0, 1.55, 0), 4, "minecraft:heart")
      else
        state.crouchTapTimer = 0.55
      end
    end
    state.wasCrouching = isCr

    -- 7. Outgoing PatPat Mod Detection on rising-edge swing while crouching (attacks keep clean vanilla arm swing!)
    local isSwinging = (player.isSwingingArm and player:isSwingingArm()) or false
    local st = (player.getSwingTime and player:getSwingTime()) or 0
    local swingEdge = isSwinging and ((not state.wasSwinging) or (st < state.lastSwingTime))
    if swingEdge then
      PAT.tryOutgoingPat()
    end
    state.wasSwinging = isSwinging
    state.lastSwingTime = st

    -- 7b. Incoming PatPat Mod Auto-Detector (detects nearby players sneaking + swinging while looking at our head!)
    if CONFIG.patPatCompat and (state.tickCount % 2 == 0) and PAT.inCd <= 0 and world and world.getPlayers then
      local myHead = pPos + vec(0, 1.35, 0)
      local myName = player:getName()
      local seenNear = {}
      for _, other in pairs(world.getPlayers()) do
        if other and other.getName and other:getName() ~= myName then
          local oName = other:getName()
          local op = other.getPos and other:getPos()
          if op then
            local d = myHead - (op + vec(0, 1.4, 0))
            local distSq = d.x * d.x + d.y * d.y + d.z * d.z
            if distSq <= 17.64 and distSq > 0.04 then
              seenNear[oName] = true
              local oCr = other.isCrouching and other:isCrouching() or false
              local oSw = other.getSwingTime and (other:getSwingTime() or 0) or 0
              local prevSw = PAT.otherSwing[oName] or 0
              if oCr and oSw > 0 and (prevSw == 0 or oSw < prevSw) then
                local oLook = other.getLookDir and other:getLookDir()
                if oLook then
                  local invLen = 1 / math.sqrt(distSq)
                  local dot = (d.x * oLook.x + d.y * oLook.y + d.z * oLook.z) * invLen
                  if dot > 0.70 then
                    PAT.onPatted(1.0)
                  end
                end
              end
              PAT.otherSwing[oName] = oSw
            end
          end
        end
      end
      for k in pairs(PAT.otherSwing) do
        if not seenNear[k] then PAT.otherSwing[k] = nil end
      end
    end

    -- 8. Full Elytra Flight Physics, Wingtip Contrails & Firework Rocket Mach Boost VFX!
    local isGliding = (poseStr == "FALL_FLYING") or (player.isGliding and player:isGliding()) or false
    local targetElytra = isGliding and 1 or 0
    state.elytraBlend = state.elytraBlend + (targetElytra - state.elytraBlend) * (1 - math.exp(-10 * dt))
    local targetBank = isGliding and clamp(-state.yawRate * 0.24, -0.52, 0.52) or 0
    state.elytraBank = state.elytraBank + (targetBank - state.elytraBank) * (1 - math.exp(-9 * dt))

    local speed3d = math.sqrt(vel.x * vel.x + vel.y * vel.y + vel.z * vel.z)
    if isGliding then
      if not state.wasGliding then
        -- Crisp aerodynamic takeoff wind-ring!
        state.forceSolve = true
        triggerShockwave(pPos, 0.32, 1.65, 0.48, false)
        spawnVfxBurst(pPos + vec(0, 0.6, 0), 8, nil, 2.0, 0.8, 0.5)
      end
      if CONFIG.vfxEnabled then
        -- Dual World-Space glowing wingtip contrails off RightElytraPivot & LeftElytraPivot!
        if CONFIG.vfxTrails then
          local rx, rz = -math.cos(bodyYawRad), -math.sin(bodyYawRad)
          local wR = getBoneWorldPos(VFX.elytraR, pPos + vec(rx * 0.65, 0.62, rz * 0.65))
          local wL = getBoneWorldPos(VFX.elytraL, pPos + vec(-rx * 0.65, 0.62, -rz * 0.65))
          local trailVel = vec(-vel.x * 0.08, -vel.y * 0.08, -vel.z * 0.08)
          spawnWorldParticle(state.tickCount % 3 == 0, wR, trailVel, 0.52, 0.92, 0, 2.2, theme.primary)
          spawnWorldParticle(state.tickCount % 3 == 1, wL, trailVel, 0.52, 0.92, 0, 2.2, theme.secondary)
        end
        -- Detect Firework Rocket / Mach Speed Surge -> Sonic Shockwave Ring + Jet Exhaust!
        if ((speed3d - state.prevSpeed3d > 4.2) or (speed3d > 21.5 and state.tickCount % 14 == 0)) and state.elytraBoostCooldown <= 0 then
          state.elytraBoostCooldown = 0.65
          triggerShockwave(pPos, 0.35, 2.0, 0.46, true)
          local boostCols = { vec(1.0, 0.88, 0.32), vec(1.0, 0.54, 0.24), theme.primary }
          for k = 1, 10 do
            local a = (k / 10) * math.pi * 2
            spawnWorldParticle(k % 2 == 1, pPos + vec(math.cos(a) * 0.25, 0.45, math.sin(a) * 0.25), vec(-vel.x * 0.28 + math.cos(a) * 1.4, -vel.y * 0.2 + math.random() * 0.6, -vel.z * 0.28 + math.sin(a) * 1.4), 0.45 + math.random() * 0.2, 1.08, 0.8, 2.0, boostCols[(k % 3) + 1])
          end
        end
      end
    end
    state.wasGliding = isGliding
    state.prevSpeed3d = speed3d

    -- 8. Automatic Minecraft Swim, Ride, 1-Block Crawl, Sit-on-Stairs & AFK Sleep Detection!
    local isRiding = (player.getVehicle and player:getVehicle() ~= nil) or false
    local isInWater = (player.isInWater and player:isInWater()) or false
    local isSwimming = (poseStr == "SWIMMING" and isInWater) or false
    local isCrawling = (poseStr == "SWIMMING" and not isInWater) or false
    local onStairBlock = false
    if grounded and horizSpeed < 0.08 and (not isRiding) and (not isSwimming) and (not isCrawling) and world and world.getBlockState then
      local b0 = world.getBlockState(pPos + vec(0, -0.05, 0))
      local b1 = world.getBlockState(pPos + vec(0, -0.55, 0))
      local id0 = (b0 and b0.id) or ""
      local id1 = (b1 and b1.id) or ""
      if id0:find("stairs") or id0:find("slab") or id1:find("stairs") or id1:find("slab") then
        onStairBlock = true
      end
    end
    if onStairBlock then
      state.stairStillTime = state.stairStillTime + dt
    else
      state.stairStillTime = 0
    end
    local canRest = (not isRiding) and (not isSwimming) and (not isCrawling) and (state.activeEmote == "none") and grounded and horizSpeed < 0.08
    local isSitStair = canRest and ((CONFIG.restPoseMode == "sit_stair") or (CONFIG.restPoseMode == "auto" and state.stairStillTime >= 0.45))
    local isSleeping = (poseStr == "SLEEPING") or (canRest and (not isSitStair) and ((CONFIG.restPoseMode == "sleep") or (CONFIG.restPoseMode == "auto" and CONFIG.afkSleepEnabled and state.afkTimer >= 15.0)))
    state.inBedSleep = (poseStr == "SLEEPING")
    local modeRate = 1 - math.exp(-9.0 * dt)
    local sleepRate = 1 - math.exp(-(isSleeping and 4.2 or 8.5) * dt)
    state.swimBlend = state.swimBlend + ((isSwimming and 1 or 0) - state.swimBlend) * modeRate
    state.rideBlend = state.rideBlend + ((isRiding and 1 or 0) - state.rideBlend) * modeRate
    state.crawlBlend = state.crawlBlend + ((isCrawling and 1 or 0) - state.crawlBlend) * modeRate
    state.sitStairBlend = state.sitStairBlend + ((isSitStair and 1 or 0) - state.sitStairBlend) * modeRate
    state.sleepBlend = state.sleepBlend + ((isSleeping and 1 or 0) - state.sleepBlend) * sleepRate

    -- AFK / Lying Sleep cozy floating pastel dream stars (1:1 synced with Web vfxSystem.ts!)
    if CONFIG.vfxEnabled and state.sleepBlend > 0.65 and state.tickCount % 14 == 0 then
      local dreamCols = { vec(0.77, 0.71, 0.99), vec(0.58, 0.77, 0.99), vec(0.88, 0.91, 1.0) }
      spawnWorldParticle(
        state.tickCount % 28 == 0,
        pPos + vec((math.random() - 0.5) * 0.45, 0.48, (math.random() - 0.5) * 0.35),
        vec((math.random() - 0.5) * 0.16, 0.36 + math.random() * 0.18, (math.random() - 0.5) * 0.16),
        1.55,
        0.78,
        -0.02,
        1.0,
        dreamCols[(state.tickCount % 3) + 1]
      )
    end

    -- 8-10. Screen UI Detector, Back/Hip Weapon Holster, Social Auto Look-At & Lantern Spark
    do
      local sc = state.social
      if sc.chatEmoteCd > 0 then sc.chatEmoteCd = math.max(0, sc.chatEmoteCd - dt) end
      if host:isHost() and (state.tickCount % 2 == 0) then
        local detMode = 0
        if CONFIG.socialUiEnabled and host.getScreen then
          local scr = host:getScreen()
          if type(scr) == "string" and scr ~= "" then
            local low = string.lower(scr)
            if low:find("chat") then
              detMode = 1
            elseif low:find("inventory") or low:find("container") or low:find("chest") or low:find("craft")
              or low:find("furnace") or low:find("smoker") or low:find("blast") or low:find("shulker")
              or low:find("barrel") or low:find("anvil") or low:find("enchant") or low:find("grindstone")
              or low:find("smithing") or low:find("loom") or low:find("cartography") or low:find("stonecutter")
              or low:find("merchant") or low:find("brewing") or low:find("hopper") or low:find("dispenser")
              or low:find("dropper") or low:find("beacon") or low:find("creative") or low:find("horse") then
              detMode = 2
            end
          end
        end
        if detMode ~= sc.lastScreenMode then
          sc.lastScreenMode = detMode
          pings.setUiMode(detMode)
        end
      end
      local uiActive = CONFIG.socialUiEnabled and grounded and (not isSwimming) and (not isCrawling) and (state.sleepBlend < 0.25) and (state.activeEmote == "none")
      local tgtChat = (uiActive and sc.uiMode == 1) and 1 or 0
      local tgtInv = (uiActive and sc.uiMode == 2) and 1 or 0
      sc.uiChatBlend = sc.uiChatBlend + (tgtChat - sc.uiChatBlend) * (1 - math.exp(-10 * dt))
      sc.uiInvBlend = sc.uiInvBlend + (tgtInv - sc.uiInvBlend) * (1 - math.exp(-10 * dt))

      -- 9. Back & Hip Weapon Holster Scanner (scans host hotbar 0..8 every 8 ticks, skips held items!)
      if host:isHost() and (state.tickCount % 8 == 3) then
        local bId, hId = "", ""
        if CONFIG.holsterEnabled and host.getSlot then
          local heldMainId = (mainStack and (mainStack.id or (mainStack.getID and mainStack:getID()))) or ""
          local offStackH = player.getHeldItem and player:getHeldItem(true)
          local heldOffId = (offStackH and (offStackH.id or (offStackH.getID and offStackH:getID()))) or ""
          local bestBack, bestBackPri = "", 0
          local bestMelee, bestMeleePri = "", 0
          for sl = 0, 8 do
            local st = host:getSlot(sl)
            if isNonEmptyItem(st) then
              local sid = st.id or (st.getID and st:getID()) or ""
              if sid ~= "" and sid ~= heldMainId and sid ~= heldOffId then
                local lsid = string.lower(sid)
                local tier = (lsid:find("netherite") and 5) or (lsid:find("diamond") and 4) or (lsid:find("iron") and 3) or (lsid:find("gold") and 2) or 1
                if lsid:find("trident") or lsid:find("mace") or lsid:find("crossbow") or lsid:find("bow") or lsid:find("shield") then
                  local pri = (lsid:find("trident") and 30) or (lsid:find("mace") and 28) or (lsid:find("bow") and 24) or (lsid:find("shield") and 20) or 18
                  if pri > bestBackPri then bestBackPri = pri; bestBack = sid end
                elseif lsid:find("sword") or lsid:find("axe") then
                  local pri = (lsid:find("sword") and 10 or 5) + tier
                  if pri > bestMeleePri then bestMeleePri = pri; bestMelee = sid end
                end
              end
            end
          end
          if bestBack ~= "" then
            bId = bestBack
            hId = bestMelee
          else
            bId = bestMelee
            hId = ""
          end
        end
        if bId ~= state.holster.lastBack or hId ~= state.holster.lastHip then
          state.holster.lastBack = bId
          state.holster.lastHip = hId
          pings.setHolster(bId, hId)
        end
      end

      -- 10. Social Friend Auto Look-At & Natural Eye Saccades (gentle glances + warm tail wag near friends!)
      local nearF = 0
      if CONFIG.socialLookEnabled and (state.tickCount % 6 == 4) and world and world.getPlayers then
        local bestD2 = 42.25 -- 6.5 blocks
        local targetY, targetP = 0, 0
        local myName = player:getName()
        local myEye = pPos + vec(0, 1.45, 0)
        for _, other in pairs(world.getPlayers()) do
          if other and other.getName and other:getName() ~= myName then
            local op = other.getPos and other:getPos()
            if op then
              local d = (op + vec(0, 1.45, 0)) - myEye
              local d2 = d.x * d.x + d.y * d.y + d.z * d.z
              if d2 > 0.09 and d2 < bestD2 then
                bestD2 = d2
                local worldAng = _atan2(-d.x, d.z)
                local relY = wrapAngleRad(bodyYawRad - worldAng)
                if math.abs(relY) < 1.35 then
                  targetY = clamp(relY, -0.58, 0.58)
                  targetP = clamp(-_atan2(d.y, math.sqrt(d.x * d.x + d.z * d.z)), -0.26, 0.28)
                end
              end
            end
          end
        end
        if bestD2 < 42.25 and horizSpeed < 0.75 and state.activeEmote == "none" and state.sleepBlend < 0.25 then
          if sc.gazeCooldown <= 0 then
            sc.targetYaw = targetY
            sc.targetPitch = targetP
            sc.gazeTimer = sc.gazeTimer + 0.3
            if sc.gazeTimer >= sc.gazeHold then
              sc.gazeTimer = 0
              sc.gazeCooldown = 2.4 + math.random() * 2.2
              sc.gazeHold = 2.6 + math.random() * 2.0
            end
          else
            sc.targetYaw = 0
            sc.targetPitch = 0
            sc.gazeCooldown = math.max(0, sc.gazeCooldown - 0.3)
          end
          if bestD2 < 14.44 then nearF = 1 end -- warm tail wag within 3.8 blocks
        else
          sc.targetYaw = 0
          sc.targetPitch = 0
        end
        sc.nearFriend = sc.nearFriend + (nearF - sc.nearFriend) * 0.45
      elseif not CONFIG.socialLookEnabled then
        sc.targetYaw = 0
        sc.targetPitch = 0
        sc.nearFriend = 0
      end
      local lookK = 1 - math.exp(-5.5 * dt)
      sc.lookYaw = sc.lookYaw + (sc.targetYaw - sc.lookYaw) * lookK
      sc.lookPitch = sc.lookPitch + (sc.targetPitch - sc.lookPitch) * lookK

      sc.saccadeTimer = sc.saccadeTimer - dt
      if sc.saccadeTimer <= 0 then
        sc.saccadeTimer = 1.4 + math.random() * 2.1
        sc.saccadeTx = (math.random() - 0.5) * 0.85
        sc.saccadeTy = (math.random() - 0.5) * 0.55
      end
      local sacK = 1 - math.exp(-12 * dt)
      sc.saccadeX = sc.saccadeX + (sc.saccadeTx - sc.saccadeX) * sacK
      sc.saccadeY = sc.saccadeY + (sc.saccadeTy - sc.saccadeY) * sacK

      -- Subtle warm lantern spark in dark areas when holding a light source
      if CONFIG.lanternPoseEnabled and CONFIG.vfxEnabled and state.env.dark > 0.45 and state.tickCount % 16 == 0 then
        local _, _, _, _, _, _, mU, oU = getHeldWeaponPose()
        if mU == "light" or oU == "light" then
          local lp = (oU == "light") and handLPos or handRPos
          spawnWorldParticle(true, lp + vec(0, 0.14, 0), vec((math.random() - 0.5) * 0.2, 0.42, (math.random() - 0.5) * 0.2), 0.72, 0.58, -0.18, 2.0, vec(1.0, 0.86, 0.42))
        end
      end
    end
  end)

  -- Blink (with organic double-blink cadence) & independent fox ear twitch + radar listen swivel
  state.blinkTimer = state.blinkTimer - dt
  if state.blinkTimer <= 0 then
    local bSpd = state.blinkDoubleQueued and 14.2 or 11.5
    state.blinkProgress = state.blinkProgress + dt * bSpd
    if state.blinkProgress >= math.pi then
      state.blinkProgress = 0
      pv.blinkProgress = 0
      if state.blinkDoubleQueued then
        state.blinkDoubleQueued = false
        state.blinkTimer = 2.6 + (math.sin(state.time * 13.7) + 1) * 1.4
      else
        state.blinkCycleCount = (state.blinkCycleCount or 0) + 1
        if state.blinkCycleCount % 3 == 1 then
          state.blinkDoubleQueued = true
          state.blinkTimer = 0.13
        else
          state.blinkTimer = 2.4 + (math.sin(state.time * 13.7) + 1) * 1.4
        end
      end
    end
  end
  state.earTwitchTimer = state.earTwitchTimer - dt
  if state.earTwitchTimer <= 0 then
    state.earTwitchEnergy = 1.0
    state.earTwitchSide = -state.earTwitchSide
    state.earTwitchTimer = 2.6 + (math.cos(state.time * 9.3) + 1) * 1.7
  end
  if state.earTwitchEnergy > 0 then
    state.earTwitchEnergy = math.max(0, state.earTwitchEnergy - dt * 5.0)
  end
  state.earListenTimer = (state.earListenTimer or 4.1) - dt
  if state.earListenTimer <= 0 then
    local pulse = math.sin(state.time * 5.7)
    if math.abs(pulse) < 0.25 then
      state.earListenTargetL = 0
      state.earListenTargetR = 0
    else
      state.earListenSide = -(state.earListenSide or -1)
      local swivel = 0.18 + math.abs(pulse) * 0.16
      state.earListenTargetL = (state.earListenSide == -1) and -swivel or (swivel * 0.22)
      state.earListenTargetR = (state.earListenSide == 1) and swivel or (-swivel * 0.22)
    end
    state.earListenTimer = 2.4 + (math.sin(state.time * 4.3) + 1) * 1.5
  end
  local earLBlend = 1 - math.exp(-6.5 * dt)
  state.earListenYawL = (state.earListenYawL or 0) + ((state.earListenTargetL or 0) - (state.earListenYawL or 0)) * earLBlend
  state.earListenYawR = (state.earListenYawR or 0) + ((state.earListenTargetR or 0) - (state.earListenYawR or 0)) * earLBlend

  -- Step standalone Special Events, Status & Cinema HUD & Foot IK
  EVENTS.step(dt)
  HUD.step(dt)
  IK.step(dt, grounded, bodyYawRad)

  -- Solve secondary physics every CONFIG.interval ticks (or immediately on impulses for 0ms latency!)
  state.ticksSinceSolve = state.ticksSinceSolve + 1
  if state.tickCount == 1 or state.forceSolve or state.ticksSinceSolve >= CONFIG.interval then
    local solveDt = clamp(dt * state.ticksSinceSolve, dt, 0.25)
    state.lastSpanDt = solveDt
    state.ticksSinceSolve = 0
    state.forceSolve = false
    solveSecondaryPhysics(solveDt, vel, bodyYawRad, grounded, state.crouchAmount, state.headPitchRate, state.headYawRate)
  end

  -- Advance all detached World-Space 3D particles & shockwave rings at 20 TPS
  stepWorldVfx(dt)

  -- 1:1 Preview Detached World-Space Glowing Trails, Ambient Motes & Signature Emote VFX
  if CONFIG.vfxEnabled then
    local theme = getVfxTheme()
    local pPos = player:getPos()
    local movingFast = horizSpeed > 0.45 or math.abs(state.yawRate) > 1.0

    -- 1. Tail Tip & Antennae detached 3D trails (stay behind in world space as you run/jump/spin!)
    if CONFIG.vfxTrails then
      if movingFast and state.tickCount % 2 == 0 then
        local tailPos = getBoneWorldPos(VFX.tailTip, pPos + vec(0, 0.55, 0))
        local isStar = (state.tickCount % 4 == 0)
        spawnWorldParticle(
          isStar,
          tailPos + vec((math.random() - 0.5) * 0.16, (math.random() - 0.5) * 0.12, (math.random() - 0.5) * 0.16),
          vec((math.random() - 0.5) * 0.45, 0.35 + math.random() * 0.45, (math.random() - 0.5) * 0.45),
          0.65 + math.random() * 0.4,
          isStar and 0.85 or 0.92,
          -0.35,
          2.4,
          pickVfxColor(theme)
        )
        if state.tickCount % 4 == 0 then
          local antBone = (state.tickCount % 8 == 0) and VFX.antL or VFX.antR
          if antBone then
            local antPos = getBoneWorldPos(antBone, pPos + vec(0, 1.45, 0))
            spawnWorldParticle(true, antPos, vec((math.random() - 0.5) * 0.3, 0.42, (math.random() - 0.5) * 0.3), 0.62, 0.72, -0.25, 2.2, theme.secondary)
          end
        end
      elseif state.tickCount % 6 == 0 then
        local tailPos = getBoneWorldPos(VFX.tailTip, pPos + vec(0, 0.55, 0))
        spawnWorldParticle(
          false,
          tailPos + vec((math.random() - 0.5) * 0.14, 0, (math.random() - 0.5) * 0.14),
          vec((math.random() - 0.5) * 0.22, 0.32 + math.random() * 0.25, (math.random() - 0.5) * 0.22),
          0.85,
          0.78,
          -0.2,
          2.0,
          pickVfxColor(theme)
        )
      end
    end

    -- 2. Detached Ambient Floating World-Space Glowing Cubes/Stars + light theme accent particles
    if CONFIG.vfxAura and state.tickCount % 4 == 0 then
      local a = math.random() * math.pi * 2
      local rad = 0.55 + math.random() * 0.95
      local isSakura = (CONFIG.vfxPreset == "sakura")
      local spawnY = isSakura and (1.55 + math.random() * 0.65) or (0.18 + math.random() * 1.15)
      local vy = isSakura and (-0.42 - math.random() * 0.25) or (0.32 + math.random() * 0.38)
      local spawnPos = pPos + vec(math.cos(a) * rad, spawnY, math.sin(a) * rad)
      local isStar = (state.tickCount % 12 == 0)
      spawnWorldParticle(
        isStar,
        spawnPos,
        vec(math.cos(a + 1.4) * 0.32, vy, math.sin(a + 1.4) * 0.32),
        1.15 + math.random() * 0.65,
        isStar and 0.76 or (0.72 + math.random() * 0.35),
        isSakura and 0.15 or -0.18,
        1.2,
        pickVfxColor(theme)
      )
      if state.tickCount % 8 == 0 then
        spawnGlowParticle(spawnPos, vec(math.cos(a + 1.4) * 0.025, isSakura and -0.04 or 0.03, math.sin(a + 1.4) * 0.025), pickVfxColor(theme), 0.72, 22, theme.ambient)
      end
    end

    -- 3. Signature Emote World-Space 3D VFX (Fox Spin helix, Star Cast pillar, Wave stars, Happy Hop fountain!)
    if state.activeEmote ~= "none" and state.emoteBlend > 0.15 then
      if state.activeEmote == "fox_spin" then
        local ha = state.time * 11.5
        local hr = 0.85 + math.sin(state.time * 6) * 0.14
        spawnWorldParticle(
          state.tickCount % 2 == 0,
          pPos + vec(math.cos(ha) * hr, 0.22 + ((state.time * 1.5) % 1.35), math.sin(ha) * hr),
          vec(-math.sin(ha) * 1.45, 0.72, math.cos(ha) * 1.45),
          0.72,
          0.95,
          -0.25,
          1.8,
          pickVfxColor(theme)
        )
      elseif state.activeEmote == "star_cast" then
        local a = math.random() * math.pi * 2
        local hr = 0.72 + math.random() * 0.45
        spawnWorldParticle(
          state.tickCount % 2 == 0,
          pPos + vec(math.cos(a) * hr, 0.1, math.sin(a) * hr),
          vec(math.cos(a + 1.57) * 0.65, 2.25 + math.random() * 1.1, math.sin(a + 1.57) * 0.65),
          0.95,
          1.05,
          -0.4,
          1.4,
          pickVfxColor(theme)
        )
      elseif state.activeEmote == "wave" and state.tickCount % 2 == 0 then
        local handPos = getBoneWorldPos(VFX.handR, pPos + vec(0, 1.35, 0))
        spawnWorldParticle(true, handPos, vec((math.random() - 0.5) * 0.8, 1.25, (math.random() - 0.5) * 0.8), 0.75, 0.9, 0.6, 1.8, theme.primary)
      elseif state.activeEmote == "happy_hop" and state.tickCount % 2 == 0 then
        local a = math.random() * math.pi * 2
        spawnWorldParticle(true, pPos + vec(math.cos(a) * 0.45, 0.9, math.sin(a) * 0.45), vec(math.cos(a) * 1.35, 2.1, math.sin(a) * 1.35), 0.8, 0.95, 2.6, 1.5, pickVfxColor(theme))
      elseif state.activeEmote == "sit_wag" and state.tickCount % 3 == 0 then
        local tailPos = getBoneWorldPos(VFX.tailTip, pPos + vec(0, 0.45, 0))
        spawnWorldParticle(false, tailPos, vec((math.random() - 0.5) * 0.45, 0.75, (math.random() - 0.5) * 0.45), 0.95, 0.85, -0.25, 1.8, theme.secondary)
      end
    end
  end
end

-- ============================================================================
-- Bindings for Rei Voxel Chibi 1:1 Rig
-- ============================================================================
local M = models.model or (models.getChildren and models:getChildren()[1])
local B = {
  avatarRoot    = findBone(M, "AvatarRoot"),
  pelvis        = findBone(M, "Pelvis"),
  lowerTorso    = findBone(M, "LowerTorso"),
  torso         = findBone(M, "Torso"),
  head          = findBone(M, "AvatarHead"),
  legR          = findBone(M, "LegR"),
  legRLower     = findBone(M, "LegRLower"),
  legL          = findBone(M, "LegL"),
  legLLower     = findBone(M, "LegLLower"),
  armR          = findBone(M, "ArmR"),
  armL          = findBone(M, "ArmL"),
  bangs         = findBone(M, "Bangs"),
  ahoge         = findBone(M, "Ahoge"),
  backHairUpper = findBone(M, "BackHairUpper"),
  backHairLower = findBone(M, "BackHairLower"),
  cheekFluffR   = findBone(M, "CheekFluffR"),
  cheekFluffL   = findBone(M, "CheekFluffL"),
  earRBase      = findBone(M, "EarRBase"),
  earRTip       = findBone(M, "EarRTip"),
  earLBase      = findBone(M, "EarLBase"),
  earLTip       = findBone(M, "EarLTip"),
  antRBase      = findBone(M, "AntennaRBase"),
  antRTip       = findBone(M, "AntennaRTip"),
  antRAura      = findBone(M, "AntennaRAura"),
  antLBase      = findBone(M, "AntennaLBase"),
  antLTip       = findBone(M, "AntennaLTip"),
  antLAura      = findBone(M, "AntennaLAura"),
  chestFluff    = findBone(M, "ChestFluff"),
  collarBell    = findBone(M, "CollarBell"),
  chokerTails   = findBone(M, "ChokerBowTails"),
  waistFrill    = findBone(M, "WaistFrill"),
  tailBow       = findBone(M, "TailBow"),
  tailBowRibR   = findBone(M, "TailBowRibbonR"),
  tailBowRibL   = findBone(M, "TailBowRibbonL"),
  tailBowCharm  = findBone(M, "TailBowCharm"),
  happyEyes     = findBone(M, "HappyEyes"),
  winceEyes     = findBone(M, "WinceEyes"),
  cheekBlush    = findBone(M, "CheekBlush"),
  eyelidR       = findBone(M, "EyelidR"),
  eyelidL       = findBone(M, "EyelidL"),
  eyeGlintR     = findBone(M, "EyeGlintR"),
  eyeGlintL     = findBone(M, "EyeGlintL"),
  sparkleEyeR   = findBone(M, "SparkleEyeR"),
  sparkleEyeL   = findBone(M, "SparkleEyeL"),
  typingBubble  = findBone(M, "TypingBubble"),
  typingDot1    = findBone(M, "TypingDot1"),
  typingDot2    = findBone(M, "TypingDot2"),
  typingDot3    = findBone(M, "TypingDot3"),
  accGlasses    = findBone(M, "Accessory_Glasses"),
}

local EQUIP = {
  customCape      = findBone(M, "CustomCape"),
  rightItem       = findBone(M, "RightItemPivot"),
  leftItem        = findBone(M, "LeftItemPivot"),
  rightElytra     = findBone(M, "RightElytraPivot"),
  leftElytra      = findBone(M, "LeftElytraPivot"),
  helmetItem      = findBone(M, "HelmetItemPivot"),
  helmet          = findBone(M, "HelmetPivot"),
  chestplate      = findBone(M, "ChestplateBodyPivot"),
  rightShoulder   = findBone(M, "RightShoulderPivot"),
  leftShoulder    = findBone(M, "LeftShoulderPivot"),
  belt            = findBone(M, "BeltPivot"),
  rightLegging    = findBone(M, "RightLeggingPivot"),
  leftLegging     = findBone(M, "LeftLeggingPivot"),
  rightBoot       = findBone(M, "RightBootPivot"),
  leftBoot        = findBone(M, "LeftBootPivot"),
  armorBootR      = findBone(M, "ArmorBootR"),
  armorBootL      = findBone(M, "ArmorBootL"),
  armorBootRMain  = findBone(M, "ArmorBootRMain"),
  armorBootLMain  = findBone(M, "ArmorBootLMain"),
  armorBootRTrim  = findBone(M, "ArmorBootRTrim"),
  armorBootLTrim  = findBone(M, "ArmorBootLTrim"),
  footPawR        = findBone(M, "FootPawR"),
  footPawL        = findBone(M, "FootPawL"),
  bootCuffR       = findBone(M, "BootCuffR"),
  bootCuffL       = findBone(M, "BootCuffL"),
  casualCollar    = findBone(M, "CasualCollar"),
  battleChest     = findBone(M, "BattleChest"),
  battleArmR      = findBone(M, "BattleArmR"),
  battleArmL      = findBone(M, "BattleArmL"),
  battleLegR      = findBone(M, "BattleLegR"),
  battleLegL      = findBone(M, "BattleLegL"),
  antROrb         = findBone(M, "AntennaROrb"),
  antLOrb         = findBone(M, "AntennaLOrb"),
  glowChest       = findBone(M, "BattleGlowChest"),
  glowArmR        = findBone(M, "BattleGlowArmR"),
  glowArmL        = findBone(M, "BattleGlowArmL"),
  glowLegR        = findBone(M, "BattleGlowLegR"),
  glowLegL        = findBone(M, "BattleGlowLegL"),
  _ok             = {},
  _bootKey        = "",
}

local XMAS = {
  head        = findBone(M, "XmasHead"),
  torso       = findBone(M, "XmasTorso"),
  armR        = findBone(M, "XmasArmR"),
  armL        = findBone(M, "XmasArmL"),
  thighR      = findBone(M, "XmasThighR"),
  thighL      = findBone(M, "XmasThighL"),
  bootR       = findBone(M, "XmasBootR"),
  bootL       = findBone(M, "XmasBootL"),
  tailBow     = findBone(M, "XmasTailBow"),
  hatTip      = findBone(M, "XmasHatTip"),
  backCape    = findBone(M, "XmasBackCape"),
  skirt       = findBone(M, "XmasSkirt"),
  scarfFront  = findBone(M, "XmasScarfFront"),
  scarfBack   = findBone(M, "XmasScarfBack"),
  collarBell  = findBone(M, "XmasCollarBell"),
  tailRibR    = findBone(M, "XmasTailRibR"),
  tailRibL    = findBone(M, "XmasTailRibL"),
  tailBell    = findBone(M, "XmasTailBell"),
  swing1      = findBone(M, "XmasSwing1"),
  swing2      = findBone(M, "XmasSwing2"),
  hoodBack    = findBone(M, "HoodBack"),
  vestStar    = findBone(M, "VestStarEmblem"),
  shortsCuffR = findBone(M, "ShortsCuffR"),
  shortsCuffL = findBone(M, "ShortsCuffL"),
  thighStrapL = findBone(M, "ThighStrapL"),
  sockGarterR = findBone(M, "SockGarterR"),
  sockGarterL = findBone(M, "SockGarterL"),
}

local tailBones = {}
for i = 1, TAIL_COUNT do
  tailBones[i] = findBone(M, "Tail" .. tostring(i - 1))
end

local lastGlowState = nil
local function syncChibiGlowParts()
  if lastGlowState == CONFIG.accessoryOn then return end
  lastGlowState = CONFIG.accessoryOn
  local on = CONFIG.accessoryOn
  applyGlowPart(EQUIP.antROrb, on, false)
  applyGlowPart(EQUIP.antLOrb, on, false)
  applyGlowPart(EQUIP.glowChest, on, false)
  applyGlowPart(EQUIP.glowArmR, on, false)
  applyGlowPart(EQUIP.glowArmL, on, false)
  applyGlowPart(EQUIP.glowLegR, on, false)
  applyGlowPart(EQUIP.glowLegL, on, false)
  applyGlowPart(B.antRAura, on, true)
  applyGlowPart(B.antLAura, on, true)
end

-- Isolate every single pivot bind in its own pcall so one unsupported ParentType never skips RightBootPivot/LeftBootPivot!
local function bindPivot(part, primaryType, fallbackType, sx, sy, sz)
  if not part then return false end
  local bound = pcall(function() part:setParentType(primaryType) end)
  if (not bound) and fallbackType then
    bound = pcall(function() part:setParentType(fallbackType) end)
  end
  if bound and sx then
    pcall(function() part:setScale(sx, sy or sx, sz or sx) end)
  end
  return bound
end

-- Bind CustomCape (real player Minecraft CAPE texture), weapon pivots, custom 3D 1st-person hands & all 9 official Armor Pivots
bindGlowVfxRig(M, tailBones[TAIL_COUNT], EQUIP.antLOrb, EQUIP.antROrb, EQUIP.rightItem, EQUIP.leftItem, EQUIP.rightElytra, EQUIP.leftElytra)
HUD.bind(M)
FP.rightArm = findBone(M, "FpRightArm")
FP.leftArm = findBone(M, "FpLeftArm")
pcall(function()
  if FP.rightArm then
    FP.rightArm:setParentType("RightArm")
    FP.rightArm:setVisible(false)
  end
  if FP.leftArm then
    FP.leftArm:setParentType("LeftArm")
    FP.leftArm:setVisible(false)
  end
  if B.typingBubble then B.typingBubble:setVisible(false) end
  for _, dot in ipairs({ B.typingDot1, B.typingDot2, B.typingDot3 }) do
    if dot then
      dot:setPrimaryRenderType("EMISSIVE_SOLID")
      dot:setLight(15, 15)
    end
  end
  if B.eyeGlintR then B.eyeGlintR:setLight(15, 15) end
  if B.eyeGlintL then B.eyeGlintL:setLight(15, 15) end
  if B.torso and B.torso.newItem then
    state.holster.backTask = B.torso:newItem("holsterBack")
    state.holster.backTask:setDisplayMode("FIXED")
    state.holster.backTask:setVisible(false)
    state.holster.hipTask = B.torso:newItem("holsterHip")
    state.holster.hipTask:setDisplayMode("FIXED")
    state.holster.hipTask:setVisible(false)
  end
end)
pcall(function()
  syncChibiGlowParts()
  if EQUIP.customCape then
    EQUIP.customCape:setPrimaryTexture("CAPE")
    pcall(function() EQUIP.customCape:setSecondaryTexture("NONE") end)
  end
end)
bindPivot(EQUIP.rightItem, "RightItemPivot", "RIGHT_ITEM_PIVOT", 0.76, 0.76, 0.76)
bindPivot(EQUIP.leftItem, "LeftItemPivot", "LEFT_ITEM_PIVOT", 0.76, 0.76, 0.76)
bindPivot(EQUIP.rightElytra, "RightElytraPivot", "RIGHT_ELYTRA_PIVOT", 0.72, 0.72, 0.72)
bindPivot(EQUIP.leftElytra, "LeftElytraPivot", "LEFT_ELYTRA_PIVOT", 0.72, 0.72, 0.72)
bindPivot(EQUIP.helmetItem, "HelmetItemPivot", "HELMET_ITEM_PIVOT", 0.88, 0.88, 0.88)
EQUIP._ok.helmet = bindPivot(EQUIP.helmet, "HelmetPivot", "HELMET_PIVOT", 0.92, 0.92, 0.92)
do
  local okBody = bindPivot(EQUIP.chestplate, "ChestplateBodyPivot", "CHESTPLATE_BODY_PIVOT", 0.68, 0.66, 0.72)
  local okRS = bindPivot(EQUIP.rightShoulder, "RightShoulderPivot", "RIGHT_SHOULDER_PIVOT", 0.62, 0.60, 0.62)
  local okLS = bindPivot(EQUIP.leftShoulder, "LeftShoulderPivot", "LEFT_SHOULDER_PIVOT", 0.62, 0.60, 0.62)
  EQUIP._ok.chest = okBody and okRS and okLS
  local okBelt = bindPivot(EQUIP.belt, "BeltPivot", "BELT_PIVOT", 0.63, 0.62, 0.66)
  local okRL = bindPivot(EQUIP.rightLegging, "RightLeggingPivot", "RIGHT_LEGGING_PIVOT", 0.60, 0.57, 0.61)
  local okLL = bindPivot(EQUIP.leftLegging, "LeftLeggingPivot", "LEFT_LEGGING_PIVOT", 0.60, 0.57, 0.61)
  EQUIP._ok.legging = okBelt and okRL and okLL
  -- Detach legacy vanilla boot pivots so Figura never renders misaligned vanilla Steve boots; use our knee-anchored 3D Fitted Chibi Boots!
  if EQUIP.rightBoot then pcall(function() EQUIP.rightBoot:setParentType("None") end) end
  if EQUIP.leftBoot then pcall(function() EQUIP.leftBoot:setParentType("None") end) end
  EQUIP._ok.boot = (EQUIP.armorBootR ~= nil) and (EQUIP.armorBootL ~= nil)
end

-- Live 3D Fitted Chibi Boots tinting (Leather + real NBT dye, Chainmail, Iron, Gold, Diamond, Netherite, modded + MC Enchantment Glint!)
function EQUIP.syncFittedBoots(active)
  local r, g, b, tr, tg, tb, glint, key = 0.86, 0.88, 0.91, 0.58, 0.62, 0.67, false, "off"
  if active then
    pcall(function()
      local st = player.getItem and player:getItem(3) or nil
      if not isNonEmptyItem(st) then return end
      local sid = string.lower(tostring(st.id or (st.getID and st:getID()) or ""))
      if st.hasGlint then
        local okG, resG = pcall(function() return st:hasGlint() end)
        if okG and resG then glint = true end
      end
      local tag = st.tag or (st.getTag and st:getTag()) or nil
      if (not glint) and type(tag) == "table" then
        local enc1 = tag.Enchantments
        local enc2 = tag["minecraft:enchantments"]
        if (type(enc1) == "table" and #enc1 > 0) or (type(enc2) == "table" and next(enc2.levels or enc2) ~= nil) then
          glint = true
        end
      end
      if string.find(sid, "netherite", 1, true) then
        r, g, b, tr, tg, tb = 0.30, 0.27, 0.31, 0.19, 0.17, 0.21
      elseif string.find(sid, "diamond", 1, true) then
        r, g, b, tr, tg, tb = 0.30, 0.90, 0.85, 0.14, 0.60, 0.62
      elseif string.find(sid, "gold", 1, true) then
        r, g, b, tr, tg, tb = 0.99, 0.85, 0.30, 0.76, 0.56, 0.14
      elseif string.find(sid, "iron", 1, true) then
        r, g, b, tr, tg, tb = 0.86, 0.88, 0.91, 0.58, 0.62, 0.67
      elseif string.find(sid, "chain", 1, true) then
        r, g, b, tr, tg, tb = 0.68, 0.72, 0.76, 0.42, 0.46, 0.50
      elseif string.find(sid, "leather", 1, true) then
        local col = 10511680 -- Vanilla #A06540 saddle brown
        if type(tag) == "table" then
          local d = tag.display
          if type(d) == "table" and type(d.color) == "number" then
            col = d.color
          else
            local dc = tag["minecraft:dyed_color"] or tag.dyed_color
            if type(dc) == "number" then
              col = dc
            elseif type(dc) == "table" and type(dc.rgb) == "number" then
              col = dc.rgb
            end
          end
        end
        r = (math.floor(col / 65536) % 256) / 255
        g = (math.floor(col / 256) % 256) / 255
        b = (col % 256) / 255
        tr, tg, tb = r * 0.64, g * 0.60, b * 0.58
      elseif string.find(sid, "copper", 1, true) then
        r, g, b, tr, tg, tb = 0.88, 0.50, 0.34, 0.56, 0.30, 0.22
      elseif string.find(sid, "emerald", 1, true) or string.find(sid, "turtle", 1, true) then
        r, g, b, tr, tg, tb = 0.28, 0.82, 0.48, 0.16, 0.52, 0.30
      elseif string.find(sid, "amethyst", 1, true) or string.find(sid, "ender", 1, true) or string.find(sid, "void", 1, true) then
        r, g, b, tr, tg, tb = 0.66, 0.44, 0.92, 0.38, 0.22, 0.60
      elseif string.find(sid, "ruby", 1, true) or string.find(sid, "crimson", 1, true) or string.find(sid, "fire", 1, true) then
        r, g, b, tr, tg, tb = 0.88, 0.26, 0.34, 0.54, 0.14, 0.20
      else
        r, g, b, tr, tg, tb = 0.72, 0.78, 0.88, 0.44, 0.50, 0.62
      end
      key = sid .. ":" .. tostring(math.floor(r * 255)) .. "," .. tostring(math.floor(g * 255)) .. "," .. tostring(math.floor(b * 255)) .. ":" .. (glint and "1" or "0")
    end)
  end
  if EQUIP._bootKey == key then return end
  EQUIP._bootKey = key
  local vis = active and (key ~= "off")
  if EQUIP.armorBootR then EQUIP.armorBootR:setVisible(vis) end
  if EQUIP.armorBootL then EQUIP.armorBootL:setVisible(vis) end
  if not vis then return end
  local rt = glint and "GLINT" or nil
  local function paintPart(part, cr, cg, cb)
    if not part then return end
    pcall(function() part:setColor(cr, cg, cb) end)
    pcall(function() part:setSecondaryRenderType(rt) end)
  end
  paintPart(EQUIP.armorBootRMain, r, g, b)
  paintPart(EQUIP.armorBootLMain, r, g, b)
  paintPart(EQUIP.armorBootRTrim, tr, tg, tb)
  paintPart(EQUIP.armorBootLTrim, tr, tg, tb)
end

-- Convert Three.js (+Z forward, YXZ Euler) bone angles (rad) to exact Figura (-Z forward, ZYX Euler) offset degrees
local function setBoneRad(bone, pitch, yaw, roll)
  if not bone then return end
  local p = pitch or 0
  local y = yaw or 0
  local r = roll or 0
  local n = ((math.abs(p) > 1e-4) and 1 or 0) + ((math.abs(y) > 1e-4) and 1 or 0) + ((math.abs(r) > 1e-4) and 1 or 0)
  if n <= 1 then
    bone:setOffsetRot(-p * RAD2DEG, y * RAD2DEG, -r * RAD2DEG)
    return
  end
  -- Exact matrix conversion: M_bb = FLIP_Y * (Ry(y) * Rx(p) * Rz(r)) * FLIP_Y -> decompose ZYX = Rz(rz)*Ry(ry)*Rx(rx)
  local cp, sp = math.cos(p), math.sin(p)
  local cy, sy = math.cos(y), math.sin(y)
  local cr, sr = math.cos(r), math.sin(r)
  local b00 = cy * cr + sy * sp * sr
  local b10 = -cp * sr
  local b20 = -sy * cr + cy * sp * sr
  local b21 = -sy * sr - cy * sp * cr
  local b22 = cy * cp
  local ry = math.asin(clamp(-b20, -1, 1))
  local rx, rz
  if math.abs(b20) < 0.9999 then
    rx = _atan2(b21, b22)
    rz = _atan2(b10, b00)
  else
    rx = _atan2(-sp, cp * cr)
    rz = 0
  end
  bone:setOffsetRot(rx * RAD2DEG, ry * RAD2DEG, rz * RAD2DEG)
end

-- Reusable render-frame scratch table (keeps LuaJ active local count far below 200 & avoids per-frame GC!)
local RF = {}

function events.render(delta, context)
  if not player:isLoaded() then return end
  applyEquipmentState(context, EQUIP._ok)
  syncChibiGlowParts()

  do
    local hasArmor, hasElytra, hasBoots, hasLeggings, hasChestplate, hasHelmet = getEquippedArmorFlags()
    local hasUpperArmor = hasChestplate or hasLeggings or hasHelmet
    local useBattleOutfit = (CONFIG.outfitMode == "battle") or (CONFIG.outfitMode == "auto" and hasUpperArmor)
    local showXmas = CONFIG.christmasOutfit and (CONFIG.outfitMode ~= "battle")
    local showCasual = (not useBattleOutfit) and (not showXmas)
    local bootsOverlayActive = CONFIG.showArmor and (EQUIP._ok.boot == true) and hasBoots
    EQUIP.syncFittedBoots(bootsOverlayActive)
    local showFootDecor = not bootsOverlayActive
    if B.waistFrill then B.waistFrill:setVisible(showCasual) end
    if EQUIP.casualCollar then EQUIP.casualCollar:setVisible(showCasual) end
    if EQUIP.battleChest then EQUIP.battleChest:setVisible(useBattleOutfit and (not showXmas)) end
    if EQUIP.battleArmR then EQUIP.battleArmR:setVisible(useBattleOutfit and (not showXmas)) end
    if EQUIP.battleArmL then EQUIP.battleArmL:setVisible(useBattleOutfit and (not showXmas)) end
    local showBattleLeg = (useBattleOutfit or (CONFIG.outfitMode == "auto" and hasBoots)) and (not bootsOverlayActive) and (not showXmas)
    if EQUIP.battleLegR then EQUIP.battleLegR:setVisible(showBattleLeg) end
    if EQUIP.battleLegL then EQUIP.battleLegL:setVisible(showBattleLeg) end
    if EQUIP.footPawR then EQUIP.footPawR:setVisible(showFootDecor) end
    if EQUIP.footPawL then EQUIP.footPawL:setVisible(showFootDecor) end
    if EQUIP.bootCuffR then EQUIP.bootCuffR:setVisible(showFootDecor and (not showXmas)) end
    if EQUIP.bootCuffL then EQUIP.bootCuffL:setVisible(showFootDecor and (not showXmas)) end
    local showCasualExtra = not showXmas
    if XMAS.hoodBack then XMAS.hoodBack:setVisible(showCasualExtra) end
    if XMAS.vestStar then XMAS.vestStar:setVisible(showCasualExtra) end
    if XMAS.shortsCuffR then XMAS.shortsCuffR:setVisible(showCasualExtra) end
    if XMAS.shortsCuffL then XMAS.shortsCuffL:setVisible(showCasualExtra) end
    if XMAS.thighStrapL then XMAS.thighStrapL:setVisible(showCasualExtra) end
    if XMAS.sockGarterR then XMAS.sockGarterR:setVisible(showCasualExtra) end
    if XMAS.sockGarterL then XMAS.sockGarterL:setVisible(showCasualExtra) end
    if XMAS.head then XMAS.head:setVisible(showXmas) end
    if XMAS.torso then XMAS.torso:setVisible(showXmas) end
    if XMAS.armR then XMAS.armR:setVisible(showXmas) end
    if XMAS.armL then XMAS.armL:setVisible(showXmas) end
    if XMAS.thighR then XMAS.thighR:setVisible(showXmas) end
    if XMAS.thighL then XMAS.thighL:setVisible(showXmas) end
    if XMAS.bootR then XMAS.bootR:setVisible(showXmas and showFootDecor) end
    if XMAS.bootL then XMAS.bootL:setVisible(showXmas and showFootDecor) end
    if XMAS.tailBow then XMAS.tailBow:setVisible(showXmas and CONFIG.showTailBow) end
    RF.showXmas = showXmas
    RF.hasElytra = hasElytra
  end

  RF.alpha = (CONFIG.interval <= 1) and delta or clamp((state.ticksSinceSolve + delta) / CONFIG.interval, 0, 1)
  RF.span = state.lastSpanDt
  updateCustomCape(EQUIP.customCape, RF.alpha, RF.span, RF.hasElytra)

  -- True 60-240 FPS delta-interpolated animation state (eliminates 20 FPS tick choppiness!)
  local pv = state.prev
  RF.t = lerp(pv.time, state.time, delta)
  RF.walkP = lerp(pv.walkPhase, state.walkPhase, delta)
  RF.walkS = lerp(pv.walkStrength, state.walkStrength, delta)
  RF.crouchA = lerp(pv.crouchAmount, state.crouchAmount, delta)
  RF.airB = lerp(pv.airBlend, state.airBlend, delta)
  RF.emTime = lerp(pv.emoteTime, state.emoteTime, delta)
  RF.emBlend = lerp(pv.emoteBlend, state.emoteBlend, delta)
  RF.headPat = lerp(pv.headPat, state.headPatEnergy, delta)
  RF.tailPoke = lerp(pv.tailPoke, state.tailPokeEnergy, delta)
  RF.earBoop = lerp(pv.earBoop, state.earBoopEnergy, delta)
  RF.sneezeT = lerp(pv.sneezeTimer, state.sneezeTimer, delta)
  RF.wetShake = lerp(pv.wetShake, state.wetShakeEnergy, delta)
  RF.hurtFlinch = lerp(pv.hurtFlinch, state.hurtFlinchEnergy, delta)
  RF.eatTreat = lerp(pv.eatTreat, state.eatTreatEnergy, delta)
  RF.sleepyYawn = lerp(pv.sleepyYawn, state.sleepyYawnEnergy, delta)
  RF.shyBlush = lerp(pv.shyBlush, state.shyBlushEnergy, delta)
  RF.cheerE = lerp(pv.victoryCheer, state.victoryCheerEnergy, delta)
  RF.curiousE = lerp(pv.curiousTilt, state.curiousTiltEnergy, delta)
  RF.curiousPos = lerp(pv.curiousTiltPos, state.curiousTiltPos, delta)
  RF.elytraB = lerp(pv.elytraBlend, state.elytraBlend, delta)
  RF.elytraBank = lerp(pv.elytraBank, state.elytraBank, delta)
  RF.swimB = lerp(pv.swimBlend, state.swimBlend, delta)
  RF.rideB = lerp(pv.rideBlend, state.rideBlend, delta)
  RF.crawlB = lerp(pv.crawlBlend, state.crawlBlend, delta)
  RF.sitStairB = lerp(pv.sitStairBlend, state.sitStairBlend, delta)
  RF.sleepB = lerp(pv.sleepBlend, state.sleepBlend, delta)
  RF.uiInvB = lerp(pv.uiInvBlend, state.social.uiInvBlend, delta)
  RF.uiChatB = lerp(pv.uiChatBlend, state.social.uiChatBlend, delta)
  RF.socialY = lerp(pv.socialYaw, state.social.lookYaw, delta)
  RF.socialP = lerp(pv.socialPitch, state.social.lookPitch, delta)
  RF.velY = lerp(pv.velY, state.currVelY, delta)

  local hasMain, hasOff, mainAct, offAct, usingItem, blocking, mainUtil, offUtil = getHeldWeaponPose()
  local em = computeEmotePose(RF.emTime, RF.emBlend, RF.t, RF.shyBlush, RF.cheerE, RF.sleepyYawn, RF.walkS, hasMain or hasOff or usingItem or blocking)
  RF.grounded = player:isOnGround()

  -- Sync Back & Hip Weapon Holster native Figura ItemTasks cleanly onto Torso
  do
    local hl = state.holster
    local showBack = CONFIG.holsterEnabled and (hl.backId ~= "") and (not RF.hasElytra)
    local showHip = CONFIG.holsterEnabled and (hl.hipId ~= "")
    if hl.backTask then
      hl.backTask:setVisible(showBack)
      if showBack then
        if hl.appliedBack ~= hl.backId then
          hl.appliedBack = hl.backId
          pcall(function() hl.backTask:setItem(hl.backId) end)
        end
        local lbid = string.lower(hl.backId)
        if lbid:find("shield") then
          hl.backTask:setPos(0, 4.1, 2.45)
          hl.backTask:setRot(0, 180, 0)
          hl.backTask:setScale(0.46, 0.46, 0.46)
        elseif lbid:find("bow") or lbid:find("trident") then
          hl.backTask:setPos(0.2, 4.3, 2.25)
          hl.backTask:setRot(0, 0, -28)
          hl.backTask:setScale(0.56, 0.56, 0.56)
        else
          hl.backTask:setPos(0.1, 4.3, 2.22)
          hl.backTask:setRot(0, 0, -45)
          hl.backTask:setScale(0.54, 0.54, 0.54)
        end
      end
    end
    if hl.hipTask then
      hl.hipTask:setVisible(showHip)
      if showHip then
        if hl.appliedHip ~= hl.hipId then
          hl.appliedHip = hl.hipId
          pcall(function() hl.hipTask:setItem(hl.hipId) end)
        end
        hl.hipTask:setPos(-3.35, 1.45, 0.35)
        hl.hipTask:setRot(0, 90, -138)
        hl.hipTask:setScale(0.46, 0.46, 0.46)
      end
    end
  end
  RF.bodyP = sampleSpring(bodyPitchSpring, RF.alpha, RF.span)
  RF.upperBodyR = sampleSpring(bodyRollSpring, RF.alpha, RF.span) + (RF.wetShake > 0.01 and (math.sin(RF.t * 28) * RF.wetShake * 0.2) or 0)
  RF.bodyR = RF.upperBodyR + RF.elytraBank * RF.elytraB

  -- Root squash & stretch, Ground-Anchored Pelvis + Invisible LowerTorso waist hinge + Contrapposto Torso
  do
    local sqY = clamp(sampleSpring(squashSpring, RF.alpha, RF.span), 0.78, 1.22)
    local sqXZ = 1 / math.sqrt(sqY)
    if B.avatarRoot then
      B.avatarRoot:setScale(sqXZ, sqY, sqXZ)
      B.avatarRoot:setOffsetRot(0, em.spinYawDeg, 0)
    end
    local pace = clamp(RF.walkS, 0, 1.35)
    local sprintK = clamp((pace - 0.85) / 0.5, 0, 1)
    local loco = 1 - em.blend
    local horizMode = clamp(RF.elytraB + RF.swimB + RF.crawlB, 0, 1)
    local specialMask = clamp(1 - horizMode - RF.rideB - RF.sitStairB - RF.sleepB, 0, 1)
    local groundMask = 1 - horizMode
    local stride = math.sin(RF.walkP) + 0.14 * math.sin(RF.walkP * 2 - 0.35)
    local doubleBounce = math.abs(math.sin(RF.walkP))
    local walkBob = RF.grounded and (doubleBounce * pace * 0.082 * loco * specialMask) or 0
    local sleepBreath = math.sin(RF.t * 1.35)
    local idleBreath = math.sin(RF.t * 2.35) * 0.012 * specialMask
    local hipShiftX = RF.grounded and (stride * pace * 0.026 * loco * specialMask) or 0
    local hipTwistY = (RF.grounded and (stride * pace * 0.085 * loco * specialMask) or 0) + math.sin(RF.t * 4.6) * 0.06 * RF.crawlB
    local hipRollZ = RF.grounded and (-stride * pace * 0.055 * loco * specialMask) or 0
    local airPelvisP = clamp(-RF.velY * 0.024, -0.14, 0.16) * RF.airB * specialMask
    local elytraPelvisR = RF.elytraBank * RF.elytraB + clamp(-state.yawRate * 0.18, -0.38, 0.38) * RF.swimB

    RF.ikDeltaR = CONFIG.footIkEnabled and lerp(IK.prevDeltaR, IK.deltaR, delta) or 0
    RF.ikDeltaL = CONFIG.footIkEnabled and lerp(IK.prevDeltaL, IK.deltaL, delta) or 0
    RF.ikPelvisDrop = CONFIG.footIkEnabled and lerp(IK.prevPelvisDrop, IK.pelvisDrop, delta) or 0
    local floorSleepB = state.inBedSleep and 0 or RF.sleepB
    local bedSleepB = state.inBedSleep and RF.sleepB or 0
    local modeOffY = math.sin(RF.t * 2.6) * 0.024 * RF.swimB - 0.04 * RF.rideB + math.sin(RF.t * 4.4) * 0.012 * RF.crawlB - 0.22 * RF.sitStairB + (-0.24 + sleepBreath * 0.008) * floorSleepB + (-0.04 + sleepBreath * 0.006) * bedSleepB
    local pelvisOffsetY = -RF.crouchA * 0.13 + walkBob + idleBreath + em.pelvisY + RF.ikPelvisDrop + modeOffY
    RF.hipLocalY = 0.45 + pelvisOffsetY

    -- Pelvis stays flat in pitch/roll while grounded, or smoothly rolls -84 deg onto right side to lie flat asleep!
    if B.pelvis then
      -- Figura X/Z are rotated 180 deg around Y vs Three.js (+Z web = -Z Figura, +X web = -X Figura)
      B.pelvis:setPos(-hipShiftX * 16, pelvisOffsetY * 16, 0)
      setBoneRad(B.pelvis, airPelvisP + 0.08 * floorSleepB, hipTwistY, elytraPelvisR - 1.46 * floorSleepB - 0.24 * bedSleepB)
    end

    -- Gentle Outgoing PatPat Reach Overlay (normal attacks use clean vanilla Minecraft arm swing!)
    local pElapsed = RF.t - PAT.outStartTime
    RF.patOutW = 0
    RF.patOutU = 0
    RF.pTorsoP = 0
    RF.pArmRP, RF.pArmRY, RF.pArmRR = 0, 0, 0
    if pElapsed >= 0 and pElapsed < 0.34 then
      local pu = clamp(pElapsed / 0.34, 0, 1)
      local pEnv = math.sin(pu * math.pi)
      RF.patOutU = pu
      RF.patOutW = pEnv
      RF.pArmRP = -1.05 * pEnv - math.sin(pu * math.pi * 2) * 0.18 * pEnv
      RF.pArmRY = 0.14 * pEnv
      RF.pArmRR = -0.10 * pEnv
      RF.pTorsoP = 0.06 * pEnv
    end

    -- Invisible LowerTorso waist hinge absorbs grounded turn banking, forward lean & cozy lying spine curve!
    local upperP = (RF.bodyP + RF.crouchA * 0.14) * groundMask * (1 - RF.sleepB)
    local upperR = RF.upperBodyR * groundMask * (1 - RF.sleepB)
    local lowerP = upperP * 0.48 + 0.08 * RF.sleepB * loco * groundMask
    local lowerR = (upperR * 0.52 + hipRollZ + 0.06 * RF.sleepB * loco) * groundMask
    local torsoP = (upperP * 0.52 + (0.04 + sprintK * 0.11) * clamp(pace, 0, 1) * loco * specialMask + (0.06 + math.sin(RF.t * 1.95) * 0.025) * RF.sitStairB * loco + (0.14 + sleepBreath * 0.04) * RF.sleepB * loco + 0.11 * RF.uiInvB * specialMask + ((em.torsoP or 0) + RF.pTorsoP) * specialMask) * groundMask
    local torsoY = (-hipTwistY * (1.65 + sprintK * 0.25) - 0.08 * RF.sleepB * loco + (em.torsoY or 0) * specialMask) * groundMask
    local torsoR = (upperR * 0.48 - hipRollZ * 0.45 + math.sin(RF.t * 0.95) * 0.028 * RF.sitStairB * loco + (0.08 + sleepBreath * 0.02) * RF.sleepB * loco + (em.torsoR or 0) * specialMask) * groundMask

    if B.lowerTorso then
      setBoneRad(B.lowerTorso, lowerP, 0, lowerR)
    end
    if B.torso then
      setBoneRad(B.torso, torsoP, torsoY, torsoR)
      local bScale = (math.sin(RF.t * 2.35) * 0.012 * (1 - RF.sleepB) + sleepBreath * 0.032 * RF.sleepB) * groundMask
      B.torso:setScale(1 + bScale * 0.55, 1 + bScale, 1 + bScale * 0.75)
    end
    RF.spineP = lowerP + torsoP
    RF.spineY = hipTwistY + torsoY
    RF.spineR = lowerR + torsoR
    RF.torsoP = torsoP
    RF.torsoY = torsoY
    RF.torsoR = torsoR

    if EQUIP.rightElytra and EQUIP.leftElytra and RF.hasElytra then
      local flare = RF.elytraB * (10 + math.sin(RF.t * 14) * 2.5)
      EQUIP.rightElytra:setOffsetRot(flare, 0, -RF.elytraBank * 28)
      EQUIP.leftElytra:setOffsetRot(flare, 0, -RF.elytraBank * 28)
    end
  end

  -- Fresh Animations / Punchy Move Legs, Arms, Parkour Air Tuck & Held Weapon Posing
  do
    local locoBlend = 1 - em.blend
    local armLoco = 1 - em.armBlend
    local pace = clamp(RF.walkS, 0, 1.35)
    local sprintK = clamp((pace - 0.85) / 0.5, 0, 1)
    local stride = clamp(math.sin(RF.walkP) + 0.16 * math.sin(RF.walkP * 2 - 0.32), -1, 1)
    local swing = stride * pace
    local liftR = RF.grounded and (math.max(0, math.cos(RF.walkP)) * pace * 0.055 * locoBlend) or 0
    local liftL = RF.grounded and (math.max(0, -math.cos(RF.walkP)) * pace * 0.055 * locoBlend) or 0
    local actArmW = clamp(RF.patOutW or 0, 0, 1)
    local punchSwing = getPunchSwing(delta) * (1 - actArmW)
    -- Strictly outward shoulder clearance: B.armR (Three armL) uses NEGATIVE roll, B.armL (Three armR) uses POSITIVE roll!
    -- Geometry already bakes natural -0.22 rad slight forward curve, so idle script offset stays clean at -0.04 rad!
    local baseLegRX, baseLegLX, baseArmRX, baseArmLX, baseArmRZ, baseArmLZ = 0, 0, -0.04, -0.04, -0.08, 0.08
    local armRYExtra, armLYExtra = 0, 0

    if RF.grounded then
      baseLegRX = swing * (0.66 + sprintK * 0.14) - RF.crouchA * 0.22
      baseLegLX = -swing * (0.66 + sprintK * 0.14) - RF.crouchA * 0.22
      baseArmRX = -swing * (0.48 + sprintK * 0.22) - 0.04 - RF.crouchA * 0.18 - punchSwing
      baseArmLX = swing * (0.48 + sprintK * 0.22) - 0.04 - RF.crouchA * 0.18
      baseArmRZ = -(0.08 + math.abs(swing) * 0.08 + sprintK * 0.06)
      baseArmLZ = 0.08 + math.abs(swing) * 0.08 + sprintK * 0.06
    else
      local airLift = clamp(RF.velY * 0.075, -0.52, 0.62)
      local jSide = state.jumpLegSide or 1
      if jSide > 0 then
        baseLegRX = -0.36 - airLift * 0.36
        baseLegLX = 0.34 - airLift * 0.36
      else
        baseLegRX = 0.34 - airLift * 0.36
        baseLegLX = -0.36 - airLift * 0.36
      end
      baseArmRX = -0.48 - airLift * 0.24 + jSide * 0.22 - punchSwing
      baseArmLX = -0.48 - airLift * 0.24 - jSide * 0.22
      baseArmRZ = -0.34
      baseArmLZ = 0.34
    end

    local legRYExtra, legLYExtra, legRZExtra, legLZExtra = 0, 0, 0, 0
    if RF.elytraB > 0.01 then
      local fl = math.sin(RF.t * 15) * 0.08
      baseLegRX = lerp(baseLegRX, 0.28 + fl, RF.elytraB)
      baseLegLX = lerp(baseLegLX, 0.28 - fl, RF.elytraB)
      baseArmRX = lerp(baseArmRX, 0.52 + fl * 0.5, RF.elytraB)
      baseArmLX = lerp(baseArmLX, 0.52 - fl * 0.5, RF.elytraB)
      baseArmRZ = lerp(baseArmRZ, -0.38, RF.elytraB)
      baseArmLZ = lerp(baseArmLZ, 0.38, RF.elytraB)
    end
    if RF.swimB > 0.01 then
      local stSin, stCos = math.sin(RF.t * 4.2), math.cos(RF.t * 4.2)
      local kick = math.sin(RF.t * 8.4)
      local sArmP = -1.65 + stSin * 0.72
      local sArmR = 0.72 + math.max(0, stCos) * 0.68
      baseLegRX = lerp(baseLegRX, 0.24 + kick * 0.36, RF.swimB)
      baseLegLX = lerp(baseLegLX, 0.24 - kick * 0.36, RF.swimB)
      legRZExtra = lerp(legRZExtra, -0.08, RF.swimB)
      legLZExtra = lerp(legLZExtra, 0.08, RF.swimB)
      baseArmRX = lerp(baseArmRX, sArmP, RF.swimB)
      baseArmLX = lerp(baseArmLX, sArmP, RF.swimB)
      armRYExtra = lerp(armRYExtra, stCos * 0.34, RF.swimB)
      armLYExtra = lerp(armLYExtra, -stCos * 0.34, RF.swimB)
      baseArmRZ = lerp(baseArmRZ, -sArmR, RF.swimB)
      baseArmLZ = lerp(baseArmLZ, sArmR, RF.swimB)
    end
    if RF.rideB > 0.01 then
      local sb = math.sin(RF.t * 5.2)
      baseLegRX = lerp(baseLegRX, -1.28 + sb * 0.03, RF.rideB)
      baseLegLX = lerp(baseLegLX, -1.28 + sb * 0.03, RF.rideB)
      legRYExtra = lerp(legRYExtra, -0.26, RF.rideB)
      legLYExtra = lerp(legLYExtra, 0.26, RF.rideB)
      legRZExtra = lerp(legRZExtra, -0.22, RF.rideB)
      legLZExtra = lerp(legLZExtra, 0.22, RF.rideB)
      baseArmRX = lerp(baseArmRX, -0.68 + sb * 0.04, RF.rideB)
      baseArmLX = lerp(baseArmLX, -0.68 + sb * 0.04, RF.rideB)
      armRYExtra = lerp(armRYExtra, 0.18, RF.rideB)
      armLYExtra = lerp(armLYExtra, -0.18, RF.rideB)
      baseArmRZ = lerp(baseArmRZ, -0.16, RF.rideB)
      baseArmLZ = lerp(baseArmLZ, 0.16, RF.rideB)
    end
    if RF.crawlB > 0.01 then
      local cMove = clamp(pace * 1.4, 0.25, 1.0)
      local cSin = math.sin(RF.t * 4.6)
      baseLegRX = lerp(baseLegRX, 0.18 - cSin * 0.34 * cMove, RF.crawlB)
      baseLegLX = lerp(baseLegLX, 0.18 + cSin * 0.34 * cMove, RF.crawlB)
      legRYExtra = lerp(legRYExtra, -0.12, RF.crawlB)
      legLYExtra = lerp(legLYExtra, 0.12, RF.crawlB)
      legRZExtra = lerp(legRZExtra, -0.18, RF.crawlB)
      legLZExtra = lerp(legLZExtra, 0.18, RF.crawlB)
      baseArmRX = lerp(baseArmRX, -1.45 + cSin * 0.48 * cMove, RF.crawlB)
      baseArmLX = lerp(baseArmLX, -1.45 - cSin * 0.48 * cMove, RF.crawlB)
      armRYExtra = lerp(armRYExtra, 0.16, RF.crawlB)
      armLYExtra = lerp(armLYExtra, -0.16, RF.crawlB)
      baseArmRZ = lerp(baseArmRZ, -0.34, RF.crawlB)
      baseArmLZ = lerp(baseArmLZ, 0.34, RF.crawlB)
    end
    if RF.sitStairB > 0.01 then
      local kickR = math.sin(RF.t * 2.15) * 0.085
      local kickL = math.sin(RF.t * 2.15 + math.pi) * 0.085
      local stArmP = -0.58 + math.sin(RF.t * 1.95) * 0.03
      baseLegRX = lerp(baseLegRX, -1.32 + kickR * 0.22, RF.sitStairB)
      baseLegLX = lerp(baseLegLX, -1.32 + kickL * 0.22, RF.sitStairB)
      legRYExtra = lerp(legRYExtra, -0.14, RF.sitStairB)
      legLYExtra = lerp(legLYExtra, 0.14, RF.sitStairB)
      legRZExtra = lerp(legRZExtra, -0.09, RF.sitStairB)
      legLZExtra = lerp(legLZExtra, 0.09, RF.sitStairB)
      baseArmRX = lerp(baseArmRX, stArmP, RF.sitStairB)
      baseArmLX = lerp(baseArmLX, stArmP, RF.sitStairB)
      armRYExtra = lerp(armRYExtra, 0.14, RF.sitStairB)
      armLYExtra = lerp(armLYExtra, -0.14, RF.sitStairB)
      baseArmRZ = lerp(baseArmRZ, -0.22, RF.sitStairB)
      baseArmLZ = lerp(baseArmLZ, 0.22, RF.sitStairB)
    end
    if RF.sleepB > 0.01 then
      -- Lying side-nap: B.legR (Three legL, top) softly curled over B.legL (Three legR, bottom flat on floor);
      -- B.armL (Three armR, bottom) tucked under cheek as pillow; B.armR (Three armL, top) draped over chest!
      local sBr = math.sin(RF.t * 1.35)
      baseLegRX = lerp(baseLegRX, -0.78, RF.sleepB)
      baseLegLX = lerp(baseLegLX, -0.38, RF.sleepB)
      legRYExtra = lerp(legRYExtra, -0.08, RF.sleepB)
      legLYExtra = lerp(legLYExtra, 0.06, RF.sleepB)
      legRZExtra = lerp(legRZExtra, -0.10, RF.sleepB)
      legLZExtra = lerp(legLZExtra, 0.06, RF.sleepB)
      baseArmRX = lerp(baseArmRX, -0.82 + sBr * 0.035, RF.sleepB)
      baseArmLX = lerp(baseArmLX, -2.28 + sBr * 0.015, RF.sleepB)
      armRYExtra = lerp(armRYExtra, 0.44, RF.sleepB)
      armLYExtra = lerp(armLYExtra, -0.22, RF.sleepB)
      baseArmRZ = lerp(baseArmRZ, -0.16, RF.sleepB)
      baseArmLZ = lerp(baseArmLZ, 0.24, RF.sleepB)
    end

    if hasMain then
      baseArmRX = baseArmRX * 0.55 - 0.34 - punchSwing * 0.75
      baseArmRZ = baseArmRZ - 0.06
      if usingItem and (mainAct == "BOW" or mainAct == "CROSSBOW" or mainAct == "SPYGLASS") then
        baseArmRX = -1.35
        baseArmLX = -1.22
        armRYExtra = -0.14
        armLYExtra = 0.42
      elseif usingItem and mainAct == "SPEAR" then
        baseArmRX = -2.45
      elseif usingItem and (mainAct == "EAT" or mainAct == "DRINK" or mainAct == "TOOT_HORN") then
        baseArmRX = -1.18 + math.sin(RF.t * 13) * 0.08
        armRYExtra = -0.32
      elseif CONFIG.lanternPoseEnabled and (not usingItem) and punchSwing < 0.05 then
        if mainUtil == "light" then
          baseArmRX = -0.84 + math.sin(RF.t * 2.1) * 0.03
          armRYExtra = -0.08
          baseArmRZ = -0.14
        elseif mainUtil == "nav" then
          baseArmRX = -0.78 + math.sin(RF.t * 2.2) * 0.025
          armRYExtra = -0.34
        end
      end
    end
    if hasOff then
      baseArmLX = baseArmLX * 0.6 - 0.26
      baseArmLZ = baseArmLZ + 0.06
      if blocking or (usingItem and offAct == "BLOCK") then
        baseArmLX = -0.95
        armLYExtra = 0.48
      elseif CONFIG.lanternPoseEnabled and (not usingItem) then
        if offUtil == "light" then
          baseArmLX = -0.88 + math.sin(RF.t * 2.1 + 0.6) * 0.03
          armLYExtra = 0.10
          baseArmLZ = 0.14
        elseif offUtil == "nav" then
          baseArmLX = -0.78 + math.sin(RF.t * 2.2) * 0.025
          armLYExtra = 0.34
        end
      end
    end

    -- Inventory / Chest Browsing Pose & Chat Thinking Hand Pose (smoothly blended, yields when using items!)
    if RF.uiInvB > 0.01 and (not usingItem) and (not blocking) then
      local rummage = math.sin(RF.t * 4.4) * 0.08
      baseArmRX = lerp(baseArmRX, -0.88 + rummage, RF.uiInvB)
      baseArmLX = lerp(baseArmLX, -0.84 - rummage, RF.uiInvB)
      armRYExtra = lerp(armRYExtra, -0.30, RF.uiInvB)
      armLYExtra = lerp(armLYExtra, 0.30, RF.uiInvB)
      baseArmRZ = lerp(baseArmRZ, -0.10, RF.uiInvB)
      baseArmLZ = lerp(baseArmLZ, 0.10, RF.uiInvB)
    end
    if RF.uiChatB > 0.01 and (not usingItem) and (not blocking) then
      baseArmRX = lerp(baseArmRX, -0.82 + math.sin(RF.t * 2.4) * 0.03, RF.uiChatB)
      armRYExtra = lerp(armRYExtra, -0.26, RF.uiChatB)
      baseArmRZ = lerp(baseArmRZ, -0.14, RF.uiChatB)
    end

    local finalLegRP = baseLegRX * locoBlend + em.legLP
    local finalLegLP = baseLegLX * locoBlend + em.legRP
    if CONFIG.footIkEnabled then
      local sitBlend = (state.renderEmote == "sit_wag") and RF.emBlend or 0
      local specialSup = clamp(RF.elytraB + RF.swimB + RF.rideB + RF.crawlB + RF.sitStairB + RF.sleepB, 0, 1)
      local ikGndMask = (1 - RF.airB) * (1 - specialSup) * (1 - sitBlend)
      local swingArcR = math.max(0, -math.cos(RF.walkP)) * clamp(pace, 0, 1.15) * locoBlend * ikGndMask
      local swingArcL = math.max(0, math.cos(RF.walkP)) * clamp(pace, 0, 1.15) * locoBlend * ikGndMask
      local tzR = -math.sin(finalLegRP) * 0.44 - swingArcR * 0.045
      local tyR = (RF.ikDeltaR + swingArcR * 0.085) - (RF.hipLocalY or 0.45)
      local tzL = -math.sin(finalLegLP) * 0.44 - swingArcL * 0.045
      local tyL = (RF.ikDeltaL + swingArcL * 0.085) - (RF.hipLocalY or 0.45)
      local gHipR, gKneeR = IK.solveLeg(tzR, tyR)
      local gHipL, gKneeL = IK.solveLeg(tzL, tyL)
      local jSide = state.jumpLegSide or 1
      local leadKnee = clamp(0.84 + math.max(0, RF.velY) * 0.04, 0.42, 1.25)
      local trailKnee = clamp(0.32 + math.max(0, -RF.velY) * 0.04, 0.18, 0.90)
      local airKneeR = (jSide > 0) and leadKnee or trailKnee
      local airKneeL = (jSide > 0) and trailKnee or leadKnee
      local hipR = lerp(gHipR, finalLegRP - airKneeR * 0.35, RF.airB)
      local kneeR = lerp(gKneeR, airKneeR, RF.airB)
      local hipL = lerp(gHipL, finalLegLP - airKneeL * 0.35, RF.airB)
      local kneeL = lerp(gKneeL, airKneeL, RF.airB)
      if RF.elytraB > 0.01 then
        local elKnee = 0.22 + math.sin(RF.t * 15) * 0.04
        hipR = lerp(hipR, finalLegRP - 0.06, RF.elytraB)
        kneeR = lerp(kneeR, elKnee, RF.elytraB)
        hipL = lerp(hipL, finalLegLP - 0.06, RF.elytraB)
        kneeL = lerp(kneeL, elKnee, RF.elytraB)
      end
      if RF.swimB > 0.01 then
        local kick = math.sin(RF.t * 8.4)
        local skR = 0.34 + math.max(0, -kick) * 0.36
        local skL = 0.34 + math.max(0, kick) * 0.36
        hipR = lerp(hipR, finalLegRP - skR * 0.28, RF.swimB)
        kneeR = lerp(kneeR, skR, RF.swimB)
        hipL = lerp(hipL, finalLegLP - skL * 0.28, RF.swimB)
        kneeL = lerp(kneeL, skL, RF.swimB)
      end
      if RF.rideB > 0.01 then
        local rk = 1.18 + math.sin(RF.t * 5.2) * 0.03
        hipR = lerp(hipR, finalLegRP, RF.rideB)
        kneeR = lerp(kneeR, rk, RF.rideB)
        hipL = lerp(hipL, finalLegLP, RF.rideB)
        kneeL = lerp(kneeL, rk, RF.rideB)
      end
      if RF.crawlB > 0.01 then
        local cSin = math.sin(RF.t * 4.6)
        local ckR = 0.46 + math.max(0, cSin) * 0.38
        local ckL = 0.46 + math.max(0, -cSin) * 0.38
        hipR = lerp(hipR, finalLegRP - ckR * 0.22, RF.crawlB)
        kneeR = lerp(kneeR, ckR, RF.crawlB)
        hipL = lerp(hipL, finalLegLP - ckL * 0.22, RF.crawlB)
        kneeL = lerp(kneeL, ckL, RF.crawlB)
      end
      if RF.sitStairB > 0.01 then
        local kickR = math.sin(RF.t * 2.15) * 0.085
        local kickL = math.sin(RF.t * 2.15 + math.pi) * 0.085
        hipR = lerp(hipR, finalLegRP, RF.sitStairB)
        kneeR = lerp(kneeR, 1.38 + kickR, RF.sitStairB)
        hipL = lerp(hipL, finalLegLP, RF.sitStairB)
        kneeL = lerp(kneeL, 1.38 + kickL, RF.sitStairB)
      end
      if RF.sleepB > 0.01 then
        hipR = lerp(hipR, finalLegRP, RF.sleepB)
        kneeR = lerp(kneeR, 0.96, RF.sleepB)
        hipL = lerp(hipL, finalLegLP, RF.sleepB)
        kneeL = lerp(kneeL, 0.54, RF.sleepB)
      end
      if sitBlend > 0.01 then
        local sitKnee = 0.28 + math.sin(RF.t * 2.2) * 0.04
        hipR = lerp(hipR, finalLegRP, sitBlend)
        kneeR = lerp(kneeR, sitKnee, sitBlend)
        hipL = lerp(hipL, finalLegLP, sitBlend)
        kneeL = lerp(kneeL, sitKnee, sitBlend)
      end
      if B.legR then B.legR:setPos(0, liftR * (1 - ikGndMask * 0.85) * 16, 0) end
      if B.legL then B.legL:setPos(0, liftL * (1 - ikGndMask * 0.85) * 16, 0) end
      setBoneRad(B.legR, hipR, legRYExtra * locoBlend + em.legLY, legRZExtra * locoBlend + em.legLR)
      setBoneRad(B.legL, hipL, legLYExtra * locoBlend + em.legRY, legLZExtra * locoBlend + em.legRR)
      setBoneRad(B.legRLower, kneeR, 0, 0)
      setBoneRad(B.legLLower, kneeL, 0, 0)
    else
      if B.legR then B.legR:setPos(0, liftR * 16, 0) end
      if B.legL then B.legL:setPos(0, liftL * 16, 0) end
      setBoneRad(B.legR, finalLegRP, legRYExtra * locoBlend + em.legLY, legRZExtra * locoBlend + em.legLR)
      setBoneRad(B.legL, finalLegLP, legLYExtra * locoBlend + em.legRY, legLZExtra * locoBlend + em.legRR)
      setBoneRad(B.legRLower, 0, 0, 0)
      setBoneRad(B.legLLower, 0, 0, 0)
    end
    local rBlend = clamp(RF.patOutW or 0, 0, 1)
    local rKeep = 1 - rBlend * 0.78
    setBoneRad(B.armR, baseArmRX * armLoco * rKeep + em.armLP + RF.pArmRP, armRYExtra * armLoco * rKeep + em.armLY + RF.pArmRY, baseArmRZ * armLoco * rKeep + em.armLR + RF.pArmRR)
    setBoneRad(B.armL, baseArmLX * armLoco + em.armRP, armLYExtra * armLoco + em.armRY, baseArmLZ * armLoco + em.armRR)
  end

  -- Head tracking (follows player look smoothly + all 11 reactions)
  do
    local headRot = player:getRot(delta)
    local bodyYaw = player:getBodyYaw(delta)
    local lookYaw = wrapAngleRad((bodyYaw - headRot.y) * DEG2RAD)
    local lookPitch = clamp(headRot.x * DEG2RAD, -1.0, 1.0)
    local patTilt = RF.headPat * 0.22 + RF.earBoop * state.earBoopSide * -0.26 + RF.curiousPos * 0.42 + math.sin(RF.t * 36) * RF.wetShake * 0.36 + math.sin(RF.t * 3.8) * RF.shyBlush * 0.12
    local sneezeHeadP = (RF.sneezeT > 0.80) and (-0.34 * ((1.15 - RF.sneezeT) / 0.35)) or ((RF.sneezeT > 0.35) and (0.42 * ((RF.sneezeT - 0.35) / 0.45)) or 0)
    local sleepyHeadP = (RF.sleepyYawn > 0.55) and (-0.28 * ((RF.sleepyYawn - 0.55) / 0.45)) or (RF.sleepyYawn * 0.28)
    local patNod = math.sin(RF.t * 10.5) * RF.headPat * 0.08 + RF.headPat * 0.08 + sneezeHeadP + sleepyHeadP + RF.shyBlush * 0.18 - RF.hurtFlinch * 0.24 - RF.cheerE * 0.18 + math.abs(math.sin(RF.t * 13.5)) * RF.eatTreat * 0.16
    local pokeGlance = RF.tailPoke * state.tailPokeDir * 0.34 + RF.shyBlush * 0.34 + math.sin(RF.t * 28) * RF.wetShake * 0.18

    local ev = state.env
    local eEn = CONFIG.envReactions and 1 or 0
    local envHeadP = (ev.hungry * 0.08 + state.lowHpFactor * 0.12 + ev.cold * 0.06) * eEn
    local envHeadY = (math.sin(RF.t * 1.45) * 0.16 * ev.dark) * eEn
    local envHeadR = (math.sin(RF.t * 26.0) * 0.045 * (ev.cold + ev.onFire * 0.6)) * eEn

    local uiHeadP = RF.uiInvB * 0.34 - RF.uiChatB * 0.06
    local uiHeadY = RF.uiInvB * math.sin(RF.t * 1.9) * 0.14
    local uiHeadR = RF.uiChatB * 0.18
    local socialMask = (1 - clamp(RF.uiInvB + RF.uiChatB + RF.emBlend, 0, 1)) * (CONFIG.socialLookEnabled and 1 or 0)
    local socHeadY = RF.socialY * socialMask
    local socHeadP = RF.socialP * socialMask

    local awakeMask = 1 - RF.sleepB * 0.88
    local sleepBreathH = math.sin(RF.t * 1.35) * 0.032 * RF.sleepB
    setBoneRad(
      B.head,
      (lookPitch - RF.crouchA * 0.10 + patNod + envHeadP + uiHeadP + socHeadP + em.headP) * awakeMask - (RF.spineP or 0) * 0.48 + RF.sitStairB * 0.04 + RF.sleepB * 0.14 + sleepBreathH,
      (lookYaw + pokeGlance + envHeadY + uiHeadY + socHeadY + em.headY) * awakeMask - (RF.spineY or 0) * 0.72 + RF.sleepB * 0.08,
      (patTilt + envHeadR + uiHeadR + em.headR) * awakeMask - (RF.spineR or 0) * 0.52 - RF.sleepB * 0.18
    )

    -- Live Facial Expressions (^ ^ Happy, > < Wince, Playful Wink, Sparkle Eyes, Double-Blink & Sleeping Eyelids, Rosy Blush + Eye Tracking!)
    local envWince = (eEn > 0.5) and ((ev.onFire > 0.35) or (ev.critHp > 0.45) or (ev.lowAir > 0.45))
    local envBlush = (eEn > 0.5) and ((ev.cold > 0.45) or (ev.heat > 0.50))
    local envDrowsy = (eEn > 0.5) and math.max(ev.hungry * 0.36, ev.heat * 0.34, ev.rain * 0.24) or 0
    local showWince = (RF.hurtFlinch > 0.28) or (RF.sneezeT > 0.46 and RF.sneezeT < 0.88) or (RF.wetShake > 0.32) or envWince
    local waveWink = (state.renderEmote == "wave" and RF.emBlend > 0.25) and (clamp(math.sin(clamp((RF.emTime - 0.22) / 1.15, 0, 1) * math.pi), 0, 1) * RF.emBlend) or 0
    local treatWink = (RF.eatTreat > 0.28 and RF.eatTreat < 0.78) and clamp((RF.eatTreat - 0.28) * 3.2, 0, 1) or 0
    local winkL = clamp(math.max(waveWink, treatWink), 0, 1)
    local isWinking = (not showWince) and (winkL > 0.35)
    local showHappy = (not showWince) and (not isWinking) and (RF.sleepB < 0.35) and ((RF.headPat > 0.25) or (RF.cheerE > 0.25) or (RF.eatTreat > 0.25))
    local showBlush = (RF.shyBlush > 0.12) or (RF.headPat > 0.22) or (RF.cheerE > 0.35) or envBlush
    local blinkP = lerp(pv.blinkProgress, state.blinkProgress, delta)
    local blinkVal = (blinkP > 0 and blinkP < math.pi) and math.sin(blinkP) or 0
    local baseLid = math.max(blinkVal, RF.sleepyYawn * 0.62, envDrowsy, clamp(RF.sleepB * 1.4, 0, 1))
    local lidCloseR = baseLid
    local lidCloseL = math.max(baseLid, winkL)
    local showLidR = (not showWince) and (not showHappy) and (lidCloseR > 0.14)
    local showLidL = (not showWince) and (not showHappy) and (lidCloseL > 0.14)
    if B.winceEyes then B.winceEyes:setVisible(showWince) end
    if B.happyEyes then B.happyEyes:setVisible(showHappy) end
    if B.cheekBlush then B.cheekBlush:setVisible(showBlush) end
    if B.eyelidR then
      B.eyelidR:setVisible(showLidR)
      if showLidR then B.eyelidR:setScale(1, clamp(lidCloseR, 0.08, 1.02), 1) end
    end
    if B.eyelidL then
      B.eyelidL:setVisible(showLidL)
      if showLidL then B.eyelidL:setScale(1, clamp(lidCloseL, 0.08, 1.02), 1) end
    end

    -- Living Eye Tracking Glints + Bright Starlight Sparkle Eyes (gated individually per open eye!)
    local eyeOpenR = CONFIG.socialLookEnabled and (not showWince) and (not showHappy) and (lidCloseR < 0.45)
    local eyeOpenL = CONFIG.socialLookEnabled and (not showWince) and (not showHappy) and (lidCloseL < 0.45)
    local showSparkle = (RF.curiousE > 0.25) or (RF.cheerE > 0.25) or (RF.eatTreat > 0.25) or (waveWink > 0.25) or (state.renderEmote == "happy_hop" and RF.emBlend > 0.25)
    if B.eyeGlintR then B.eyeGlintR:setVisible(eyeOpenR and not showSparkle) end
    if B.eyeGlintL then B.eyeGlintL:setVisible(eyeOpenL and not showSparkle) end
    if B.sparkleEyeR then B.sparkleEyeR:setVisible(eyeOpenR and showSparkle) end
    if B.sparkleEyeL then B.sparkleEyeL:setVisible(eyeOpenL and showSparkle) end
    if eyeOpenR or eyeOpenL then
      local gx = clamp((lookYaw + socHeadY) * 0.48 + state.social.saccadeX * 0.35, -0.45, 0.45)
      local gy = clamp(-(lookPitch + socHeadP) * 0.26 + state.social.saccadeY * 0.18, -0.22, 0.22)
      if B.eyeGlintR then B.eyeGlintR:setPos(gx, gy, 0) end
      if B.eyeGlintL then B.eyeGlintL:setPos(gx, gy, 0) end
      if showSparkle then
        local spS = 0.92 + math.sin(RF.t * 11.5) * 0.12
        if B.sparkleEyeR then B.sparkleEyeR:setPos(gx * 0.55, gy * 0.55, 0):setScale(spS, spS, 1) end
        if B.sparkleEyeL then B.sparkleEyeL:setPos(gx * 0.55, gy * 0.55, 0):setScale(spS, spS, 1) end
      end
    end

    -- 3D Chat Typing Indicator Bubble ('...' with smooth staggered wave dots when Chat is open!)
    if B.typingBubble then
      local showTyp = CONFIG.socialUiEnabled and (RF.uiChatB > 0.04)
      B.typingBubble:setVisible(showTyp)
      if showTyp then
        local sPop = 0.35 + 0.65 * RF.uiChatB
        B.typingBubble:setScale(sPop, sPop, sPop)
        B.typingBubble:setPos(0, math.sin(RF.t * 2.8) * 0.32, 0)
        if B.typingDot1 then B.typingDot1:setPos(0, math.max(0, math.sin(RF.t * 5.8)) * 0.55, 0) end
        if B.typingDot2 then B.typingDot2:setPos(0, math.max(0, math.sin(RF.t * 5.8 - 1.05)) * 0.55, 0) end
        if B.typingDot3 then B.typingDot3:setPos(0, math.max(0, math.sin(RF.t * 5.8 - 2.10)) * 0.55, 0) end
      end
    end

    -- Wearable 3D Glasses Accessory synced across multiplayer via Action Wheel!
    if B.accGlasses then B.accGlasses:setVisible(CONFIG.accGlasses) end
  end

  -- Secondary Physics Chains (Ears, Antennae, Hair, Choker Ribbons, Skirt Hem, 5-Segment Tail & Bow!)
  do
    local alpha, span = RF.alpha, RF.span
    local p, y, r
    local rp, ry, rr = sampleEuler(ribbonSwag, alpha, span)
    local hp, hy, hr = sampleEuler(skirtHem, alpha, span)
    -- Subtract generic Cin spring rest offsets so Rei's angled EarRMount/EarLMount stay seated with 0-deg idle drift!
    p, y, r = sampleEuler(earLBase, alpha, span); setBoneRad(B.earRBase, (p - 0.08) * 0.68, (y + 0.08) * 0.52, (r - 0.24) * 0.68)
    p, y, r = sampleEuler(earLTip,  alpha, span); setBoneRad(B.earRTip,  (p - 0.05) * 0.78, y * 0.58, (r - 0.08) * 0.78)
    p, y, r = sampleEuler(earRBase, alpha, span); setBoneRad(B.earLBase, (p - 0.08) * 0.68, (y - 0.08) * 0.52, (r + 0.24) * 0.68)
    p, y, r = sampleEuler(earRTip,  alpha, span); setBoneRad(B.earLTip,  (p - 0.05) * 0.78, y * 0.58, (r + 0.08) * 0.78)

    p, y, r = sampleEuler(antLBase, alpha, span)
    setBoneRad(B.antRBase, p, y, r)
    setBoneRad(B.ahoge, p * 0.45 + rp * 0.14, y * 0.25, r * 0.5 + rr * 0.16)
    p, y, r = sampleEuler(antLTip,  alpha, span); setBoneRad(B.antRTip,  p, y, r)
    p, y, r = sampleEuler(antRBase, alpha, span); setBoneRad(B.antLBase, p, y, r)
    p, y, r = sampleEuler(antRTip,  alpha, span); setBoneRad(B.antLTip,  p, y, r)

    local auraScale = 1.0 + math.sin(RF.t * 3.0) * 0.05
    if B.antRAura then B.antRAura:setVisible(CONFIG.accessoryOn); B.antRAura:setScale(auraScale, auraScale, auraScale) end
    if B.antLAura then B.antLAura:setVisible(CONFIG.accessoryOn); B.antLAura:setScale(auraScale, auraScale, auraScale) end
    if EQUIP.antROrb then EQUIP.antROrb:setVisible(CONFIG.accessoryOn) end
    if EQUIP.antLOrb then EQUIP.antLOrb:setVisible(CONFIG.accessoryOn) end

    p, y, r = sampleEuler(cheekFluffL, alpha, span); setBoneRad(B.cheekFluffR, p, y, r)
    p, y, r = sampleEuler(cheekFluffR, alpha, span); setBoneRad(B.cheekFluffL, p, y, r)
    p, y, r = sampleEuler(bangsFluff,  alpha, span); setBoneRad(B.bangs, p * 0.55, y * 0.35, r * 0.45)

    p, y, r = sampleEuler(chestFluff, alpha, span)
    setBoneRad(B.chestFluff, p * 0.55, y * 0.35, r * 0.5)
    setBoneRad(B.chokerTails, rp * 0.85, ry * 0.55, rr * 0.95)
    setBoneRad(B.collarBell, p * 0.7 + rp * 0.45 + (RF.torsoP or 0) * 0.25, y * 0.5 + ry * 0.4 - (RF.torsoY or 0) * 0.35, r * 0.85 + rr * 0.65 - (RF.torsoR or 0) * 0.4)
    setBoneRad(B.waistFrill, -RF.bodyP * 0.18 + hp * 0.72 + (RF.grounded and 0 or 0.14), -(RF.torsoY or 0) * 0.28 + hy * 0.52, -RF.bodyR * 0.22 + hr * 0.68)

    local hairLift = (RF.grounded and 0 or 0.16) + em.hairFloat * 0.28 + RF.elytraB * 0.32
    p, y, r = sampleEuler(tailSprings[1], alpha, span)
    setBoneRad(B.backHairUpper, hairLift + math.max(-0.08, p * 0.22 + rp * 0.22), y * 0.20 + ry * 0.18, r * 0.20 + rr * 0.22)
    p, y, r = sampleEuler(tailSprings[2], alpha, span)
    setBoneRad(B.backHairLower, hairLift * 0.5 + p * 0.25 + rp * 0.28, y * 0.22 + ry * 0.24, r * 0.22 + rr * 0.28)

    for i = 1, TAIL_COUNT do
      local tp, ty, tr = sampleEuler(tailSprings[i], alpha, span)
      local ts = (i == 1 and 0.48) or (i == 2 and 0.66) or 0.86
      setBoneRad(tailBones[i], tp * ts, ty * ts, tr * ts)
    end

    if B.tailBow then B.tailBow:setVisible(CONFIG.showTailBow and (not RF.showXmas)) end
    p, y, r = sampleEuler(tailSprings[2], alpha, span)
    local fP = math.max(-0.20, -p * 0.42 + rp * 0.32)
    setBoneRad(B.tailBowRibR, fP + math.sin(RF.walkP * 1.5) * 0.05, y * 0.40 + ry * 0.42, r * 0.48 + rr * 0.46 + 0.04)
    setBoneRad(B.tailBowRibL, fP - math.sin(RF.walkP * 1.5) * 0.05, y * 0.40 + ry * 0.42, r * 0.48 + rr * 0.46 - 0.04)
    setBoneRad(B.tailBowCharm, -p * 0.35 + rp * 0.24, 0, -y * 0.55 - rr * 0.36)
    if RF.showXmas then
      local xAir = RF.grounded and 0 or 0.14
      setBoneRad(XMAS.hatTip, rp * 0.72 + xAir * 0.6, ry * 0.38, rr * 0.85 + math.sin(RF.t * 2.2) * 0.03)
      setBoneRad(XMAS.backCape, math.max(-0.08, -RF.bodyP * 0.22 + hp * 0.82 + xAir), -(RF.torsoY or 0) * 0.32 + hy * 0.55, -RF.bodyR * 0.24 + hr * 0.72)
      setBoneRad(XMAS.skirt, -RF.bodyP * 0.16 + hp * 0.68 + xAir * 0.75, -(RF.torsoY or 0) * 0.24 + hy * 0.48, -RF.bodyR * 0.20 + hr * 0.62)
      setBoneRad(XMAS.scarfFront, rp * 0.78 + math.sin(RF.t * 2.5) * 0.03, ry * 0.42, rr * 0.88)
      setBoneRad(XMAS.scarfBack, math.max(-0.06, rp * 0.86 + xAir), ry * 0.48, rr * 0.92)
      setBoneRad(XMAS.collarBell, rp * 0.62 + (RF.torsoP or 0) * 0.24, ry * 0.38, rr * 0.78 - (RF.torsoR or 0) * 0.35)
      setBoneRad(XMAS.tailRibR, math.max(-0.18, p * 0.34 + rp * 0.30) + math.sin(RF.walkP * 1.5) * 0.05, y * 0.42 + ry * 0.40, r * 0.48 + rr * 0.44 + 0.04)
      setBoneRad(XMAS.tailRibL, math.max(-0.18, p * 0.34 + rp * 0.30) - math.sin(RF.walkP * 1.5) * 0.05, y * 0.42 + ry * 0.40, r * 0.48 + rr * 0.44 - 0.04)
      setBoneRad(XMAS.tailBell, math.max(-0.12, p * 0.28 + rp * 0.26), 0, -y * 0.48 - rr * 0.38)
      setBoneRad(XMAS.swing1, rp * 0.68 + math.sin(RF.t * 2.4) * 0.04, ry * 0.36, rr * 0.74)
      setBoneRad(XMAS.swing2, rp * 0.62 + math.cos(RF.t * 2.3) * 0.04, ry * 0.34, rr * 0.70)
    end
  end

  -- Custom 3D First-Person Chibi Hands subtle motion (vanilla RightArm handles normal swings cleanly!)
  if context == "FIRST_PERSON" and CONFIG.customFpHands then
    local fpSway = math.sin(RF.t * 2.2) * 1.2
    local fpPatX = (RF.patOutW > 0.001) and (math.sin((RF.patOutU or 0) * math.pi * 2) * 8 * RF.patOutW) or 0
    if FP.rightArm then
      FP.rightArm:setOffsetRot(fpSway + fpPatX, 0, 0)
    end
    if FP.leftArm then
      FP.leftArm:setOffsetRot(-fpSway * 0.85, 0, 0)
    end
  end

  -- Host-Only Figura F5 Camera Director
  -- Uses RELATIVE Figura APIs (setOffsetCameraPivot / setOffsetCameraRot) so player mouse look & world position
  -- are never hijacked, and flips Z vs Three.js (+Z in Figura setCameraPos moves camera FORWARD/closer, -Z pulls back!).
  if host:isHost() then
    if context == "RENDER" or context == "FIRST_PERSON" then
      HUD.render(delta)
    end
    if CONFIG.cameraDirector ~= "off" and (not renderer:isFirstPerson()) then
      HUD.camDirectorActive = true
      pcall(function()
        local ct = RF.t
        -- Multi-octave organic handheld cinema Steadicam micro-breathing
        local hhX = (math.sin(ct * 0.73) * 0.55 + math.sin(ct * 1.61 + 1.2) * 0.30) * 0.045
        local hhY = (math.cos(ct * 0.61 + 0.5) * 0.60 + math.sin(ct * 1.37 + 2.1) * 0.28) * 0.038
        local hhR = (math.sin(ct * 0.52 + 0.8) * 0.65 + math.cos(ct * 1.28) * 0.35) * 0.45
        if CONFIG.cameraDirector == "cinematic" then
          -- 5-Shot Filmic Choreography in F5
          local ph = ct * 0.34
          local dolly = math.sin(ph * 0.72) * 0.42
          local truckX = -math.sin(ph) * 0.72 + hhX
          local craneY = 0.06 + math.cos(ph * 0.85) * 0.24 + hhY
          local pitchDeg = math.sin(ph * 0.85) * 3.0
          local yawDeg = math.sin(ph) * 9.5 + math.cos(ph * 0.5) * 2.5
          local rollDeg = clamp(math.sin(ph * 0.9) * 2.2 + hhR, -4.8, 4.8)
          renderer:setOffsetCameraPivot(0, -0.18 + math.sin(ph * 0.65) * 0.10, 0)
          renderer:setCameraPos(truckX, craneY, 0.22 + dolly)
          renderer:setOffsetCameraRot(pitchDeg, yawDeg, rollDeg)
          renderer:setFOV(clamp(0.96 - dolly * 0.08, 0.84, 1.04))
        else
          -- Showcase 5-shot cinematic dolly & gentle crane drift in F5 (+Z = closer, -Z = farther)
          local ph = ct * 0.38
          renderer:setOffsetCameraPivot(0, -0.20 + math.sin(ph * 0.7) * 0.10, 0)
          renderer:setCameraPos(-math.sin(ph) * 0.68 + hhX, 0.08 + math.cos(ph * 0.8) * 0.18 + hhY, 0.24 - math.cos(ph) * 0.34)
          renderer:setOffsetCameraRot(math.sin(ph * 0.7) * 2.2, math.sin(ph) * 8.0, math.sin(ph * 0.9) * 1.8 + hhR)
          renderer:setFOV(1.0 + math.sin(ph * 0.6) * 0.04)
        end
      end)
    elseif HUD.camDirectorActive then
      HUD.camDirectorActive = false
      pcall(function()
        renderer:setOffsetCameraPivot(nil)
        renderer:setCameraPos(nil)
        renderer:setOffsetCameraRot(nil)
        renderer:setFOV(nil)
      end)
    end
  end
end
