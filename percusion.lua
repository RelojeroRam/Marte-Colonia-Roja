-- percusion.lua =================================================
-- Generador de percusion con variaciones aleatorias y efectos
-- de ciencia ficcion para MARTE: COLONIA ROJA.
-- Sintetizador heredado de music.lua de Cave Planet Zoom,
-- reducido a percusion + FX: sin melodia, sin bajo.
-- API: load / update(dt, combate)
local percusion = {}
local SR = 44100
local MAX_ARM = 28
local function bl_wave(ph, f, tipo)
  local hmax = math.floor((SR * 0.45) / f)
  if hmax > MAX_ARM then hmax = MAX_ARM end
  if hmax < 1 then hmax = 1 end
  local w = 2 * math.pi * ph
  local v = 0
  if tipo == "cua" then
    for h = 1, hmax, 2 do v = v + math.sin(w * h) / h end
    v = v * 1.2
  elseif tipo == "sie" then
    for h = 1, hmax do
      v = v + math.sin(w * h) / h * ((h % 2 == 1) and 1 or -1)
    end
    v = v * 0.6
  else  -- tri
    local sgn = 1
    for h = 1, hmax, 2 do
      v = v + sgn * math.sin(w * h) / (h * h)
      sgn = -sgn
    end
    v = v * 0.81
  end
  return v
end

local function makeSample(o)
  -- eco: cola de sala horneada en la muestra (profundidad sin 8 bits)
  local cola = o.eco and math.floor(SR * 0.45) or 0
  local n = math.max(16, math.floor(SR * o.dur)) + cola
  local data = love.sound.newSoundData(n, SR, 16, 1)
  local f0 = o.f0 or 440
  local f1 = o.f1 or f0
  local atk = o.atk or 0.005
  local rel = o.rel or (o.dur * 0.5)
  local harm = o.harm
  local lp = o.lp                -- paso bajo (Hz); nil = casi sin filtrar
  local hp = o.hp or 0           -- paso alto (Hz)
  local det = o.detune or 0      -- 2º oscilador desafinado: grosor analógico
  local drive = o.drive or 1     -- saturación suave (>1)
  local fase, fase2 = 0, 0
  local buf = {}
  local nbase = n - cola
  for i = 0, nbase - 1 do
    local t = i / SR
    local p = t / o.dur
    local f = f0 + (f1 - f0) * p
    if o.vibr and o.vibr > 0 then
      f = f * (1 + o.vibr * math.sin(2 * math.pi * (o.vibf or 6) * t))
    end
    fase = fase + f / SR
    local v
    if o.onda == "rui" then
      v = math.random() * 2 - 1
elseif harm then
v = 0
for _, h in ipairs(harm) do
local m = h.m or h[1] or 1
local a = h.a or h[2] or 1
v = v + math.sin(2 * math.pi * fase * m) * a
end
    else
      local tipo = o.onda or "cua"
      v = bl_wave(fase % 1, f, tipo)
      if det > 0 then
        fase2 = fase2 + (f * (1 + det)) / SR
        v = (v + bl_wave(fase2 % 1, f, tipo) * 0.6) * 0.7
      end
    end
    if o.noise and o.noise > 0 then
      v = v * (1 - o.noise) + (math.random() * 2 - 1) * o.noise
    end
    -- Ataque suavizado y release exponencial: adiós a los clicks
    local env = 1
    if t < atk then local a = t / atk; env = a * a * (3 - 2 * a) end
    local trest = o.dur - t
    if trest < rel then local r = trest / rel; env = env * r * r end
    v = v * env
    if drive ~= 1 then
      v = v * drive
      v = v / (1 + math.abs(v) * 0.35)   -- clip blando, no escalonado
    end
    buf[i] = v
  end
  for i = nbase, n - 1 do buf[i] = 0 end
  -- Filtros post: paso bajo de 2 polos (redondea) y paso alto opcional
  local cut = lp or (SR * 0.42)
  if cut < SR * 0.45 then
    local a = 1 - math.exp(-2 * math.pi * cut / SR)
    for _ = 1, 2 do
      local y = 0
      for i = 0, n - 1 do y = y + a * (buf[i] - y); buf[i] = y end
    end
  end
  if hp > 0 then
    local a = 1 - math.exp(-2 * math.pi * hp / SR)
    local y = 0
    for i = 0, n - 1 do
      local x = buf[i]
      y = y + a * (x - y)
      buf[i] = x - y
    end
  end
  -- Sala: tres rebotes suaves y cada vez mas oscuros (eco de cueva
  -- marciana, no de consola). La cola ya viene en el tamano n.
  if o.eco then
    local seco = {}
    for i = 0, n - 1 do seco[i] = buf[i] end
    local rebotes = {{0.09, 0.32}, {0.17, 0.20}, {0.27, 0.12}}
    for _, r in ipairs(rebotes) do
      local d = math.floor(SR * r[1])
      local y = 0
      local a = 1 - math.exp(-2 * math.pi * 1600 / SR)  -- rebote oscuro
      for i = 0, nbase - 1 do
        y = y + a * (seco[i] - y)
        if i + d < n then buf[i + d] = buf[i + d] + y * r[2] * o.eco end
      end
    end
  end
  -- Normaliza el pico y aplica el vol de la receta (el balance entre
  -- instrumentos lo sigue llevando inst.vol en play(), como siempre)
  local peak = 0
  for i = 0, n - 1 do
    local a = math.abs(buf[i])
    if a > peak then peak = a end
  end
  local g = (peak > 0.0001) and (1 / peak) or 1
  for i = 0, n - 1 do
    local v = buf[i] * g * (o.vol or 0.5)
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    data:setSample(i, v)
  end
  return data
end
local INST = {}
local function buildInstruments()
    INST = {
        bombo = {data = makeSample({onda="tri", f0=110, f1=40, dur=0.38, atk=0.004, rel=0.30, lp=260, drive=1.4, noise=0.04, eco=0.7, vol=0.6}), vol=0.75},
        caja  = {data = makeSample({onda="tri", f0=190, f1=155, dur=0.18, atk=0.003, rel=0.14, noise=0.65, hp=600, lp=4200, eco=1.0, vol=0.5}), vol=0.55},
        hat   = {data = makeSample({onda="rui", dur=0.08, atk=0.004, rel=0.07, hp=5500, lp=8000, eco=0.5, vol=0.5}), vol=0.32},
        tom   = {data = makeSample({onda="tri", f0=185, f1=88, dur=0.30, atk=0.004, rel=0.24, lp=800, eco=0.9, vol=0.5}), vol=0.55},
        cencerro = {data = makeSample({harm={{1,1},{1.5,0.8},{2.2,0.4}}, f0=540, dur=0.18, atk=0.003, rel=0.14, hp=400, lp=3400, eco=0.8, vol=0.4}), vol=0.3},
        -- efectos de ciencia ficcion
        laser = {data = makeSample({onda="sie", f0=900, f1=240, dur=0.16, atk=0.002, rel=0.1, lp=4500, vol=0.4}), vol=0.35},
        barrido = {data = makeSample({onda="sie", f0=200, f1=900, dur=0.5, atk=0.01, rel=0.3, lp=3800, vol=0.4}), vol=0.3},
        theremin = {data = makeSample({harm={{1,1},{2,0.25}}, f0=660, f1=990, dur=0.9, atk=0.15, rel=0.5, vibr=0.03, vibf=5.5, lp=4200, vol=0.35}), vol=0.35},
        radio = {data = makeSample({onda="cua", f0=1250, f1=1250, dur=0.07, atk=0.001, rel=0.04, lp=6000, vol=0.35}), vol=0.3},
        viento = {data = makeSample({onda="rui", dur=2.5, atk=0.8, rel=1.2, lp=750, vol=0.5}), vol=0.35},
    }
    for _,inst in pairs(INST) do
        inst.src = love.audio.newSource(inst.data, "static")
    end
end

local function tocar(nombre, vol, tono)
    local inst = INST[nombre]
    if not inst then return end
    local ok, c = pcall(function() return inst.src:clone() end)
    if not ok or not c then return end
    c:setVolume((vol or 1) * inst.vol)
    if tono then c:setPitch(tono) end
    c:play()
end

-- Secuenciador generativo: 16 pasos por compas, patron nuevo
-- cada compas segun probabilidades. La densidad deriva sola
-- y sube cuando hay combate.
local paso, acc, compas = 0, 0, 0
local densidad = 0.35
local patron = {}

local function nuevoPatron(combate)
    patron = {}
    local d = densidad + (combate and 0.25 or 0)
    for s = 1, 16 do
        local ev = {}
        if s == 1 or s == 9 or math.random() < d * 0.35 then ev[#ev+1] = "bombo" end
        if s == 5 or s == 13 or math.random() < d * 0.18 then ev[#ev+1] = "caja" end
        if math.random() < 0.25 + d * 0.6 then ev[#ev+1] = "hat" end
        if math.random() < d * 0.12 then ev[#ev+1] = "tom" end
        if math.random() < d * 0.05 then ev[#ev+1] = "cencerro" end
        patron[s] = ev
    end
end

function percusion.load()
    pcall(buildInstruments)
    nuevoPatron(false)
end

function percusion.update(dt, combate)
    if not INST.bombo then return end
    local bpm = combate and 112 or 92
    acc = acc + dt
    local durPaso = 60 / bpm / 4
    while acc >= durPaso do
        acc = acc - durPaso
        paso = paso % 16 + 1
        if paso == 1 then
            compas = compas + 1
            -- la densidad pasea al azar, sin salir de su cauce
            densidad = math.max(0.15, math.min(0.75, densidad + (math.random() - 0.5) * 0.18))
            nuevoPatron(combate)
            -- efectos de ciencia ficcion, escasos y al azar
            local r = math.random()
            if r < 0.10 then tocar("theremin", 0.8, 0.8 + math.random() * 0.5)
            elseif r < 0.18 then tocar("barrido", 0.7)
            elseif r < 0.26 then tocar("laser", 0.6, 0.7 + math.random() * 0.6)
            elseif r < 0.32 then tocar("viento", 0.7) end
        end
        for _,nombre in ipairs(patron[paso]) do
            tocar(nombre, 0.75 + math.random() * 0.35, 0.97 + math.random() * 0.06)
        end
        if math.random() < 0.03 then tocar("radio", 0.8, 0.9 + math.random() * 0.3) end
    end
end

return percusion
