-- Coin Chase

local cupid = require("cupid")

local WIDTH, HEIGHT = 800, 600

--list of wall boxes (x, y top-left corner; w, h size)
local walls = {
    --outer border
  { x = 0, y = 0, w = WIDTH, h = 40 },
  { x = 0, y = HEIGHT - 40, w = WIDTH, h = 40 },
  { x = 0, y = 0, w = 40, h = HEIGHT },
  { x = WIDTH - 40, y = 0, w = 40, h = HEIGHT },
  -- interior walls
  {x = 120, y = 120, w = 200, h = 40},
  {x = 120, y = 220, w = 200, h = 40},
  {x = 387, y = 40, w = 30, h = 40},
  {x = 480, y = 120, w = 200, h = 40},
  {x = 480, y = 220, w = 200, h = 40},
  {x = 280, y = 120, w = 200, h = 40},
  {x = 120, y = 440, w = 200, h = 40},
  {x = 220, y = 440, w = 260, h = 40},
  {x = 480, y = 440, w = 200, h = 40},
  {x = 200, y = 240, w = 40, h = 220},
  {x = 200, y = 200, w = 40, h = 40},
  {x = 560, y = 240, w = 40, h = 220},
  {x = 560, y = 200, w = 40, h = 40},
  {x = 387, y = 480, w = 30, h = 100},
}

local coin
local slimes = {}

local state = "title" --"title", "play", "over" or "win"
local score = 0
local best = 0
local hearts = 3
local hurtTime = 0 --while this is above 0, slimes can't hurt the player
local time = 0

local player = { x = 384, y = 284, w = 32, h = 32, speed = 269 }

local images = {}
local sound = {}
local music
local font, bigFont

local power, trap, chaser 
local powerTimer, trapTimer = 5, 7
local speedTime = 0
local nextChaser = 15
-- scale and draw an image to fit inside a box
local function drawSprite(image, box)
  local scaleX = box.w / image:getWidth()
  local scaleY = box.h / image:getHeight()
  love.graphics.draw(image, box.x, box.y, 0, scaleX, scaleY)
end

local function drawAnimated(sprite, box)
    local frame = math.floor(time * sprite.fps) % sprite.frames + 1
    local scaleX = box.w / sprite.width
    local scaleY = box.h / sprite.height
    love.graphics.draw(sprite.image, sprite.quads[frame], box.x, box.y, 0, scaleX, scaleY)
end
local function play(sound)
    sound:stop()
    sound:play()
end
local function freeSpot(w, h)
    while true do
        local box = {
            x = love.math.random(0, WIDTH - w),
            y = love.math.random(0, HEIGHT - h),
            w = w,
            h = h,
        }
        local free = true
        for _, wall in ipairs(walls) do
            if cupid.overlaps(box, wall) then
                free = false
            end
        end
        if free then
            return box
        end
    end
end
local function placeCoin()
    repeat
        coin = freeSpot(32, 32)
    until not cupid.overlaps(coin, player)
end

local function addSlime()
    local slime
    repeat
        slime = freeSpot(32, 32)
    until math.abs(slime.x - player.x) + math.abs(slime.y - player.y) > 250
    --pick a random diagonal direction at 120px/s
    slime.vx, slime.vy = 120, 120
    if love.math.random(2) == 1 then
        slime.vx = -120
    end
    if love.math.random(2) == 1 then
        slime.vy = -120
    end
    table.insert(slimes, slime)
end
local function itemSpot()
    local box
    repeat
        box = freeSpot(32, 32)
    until not cupid.overlaps(box, player) and not cupid.overlaps(box, coin)
    return box
end

local function placePower()
    power = itemSpot()
    local roll = love.math.random(100)
    if roll <= 47 then
        power.kind = "speed"
    elseif roll <= 95 then
        power.kind = "heal"
    else
        power.kind = "nuke"
    end
    power.life = 12
end

local function usePower(kind)
    if kind == "speed" then
        player.speed = 400
        speedTime = 7
    elseif kind == "heal" then
        hearts = math.min(hearts + 1, 3)
    elseif kind == "nuke" then
        slimes = {}
        if chaser then
            chaser = nil
            nextChaser = score + 15
        end
    end
end

-- reset game state for a new round
local function startGame()
    state = "play"
    score = 0
    hearts = 3
    hurtTime = 0
    player.x, player.y = 384, 284
    slimes = {}
    power, trap, chaser = nil, nil, nil
    powerTimer, trapTimer = 5, 7
    player.speed = 269
    speedTime = 0
    nextChaser = 15
    placeCoin()
    addSlime()
    addSlime()
end

function love.load()
  -- keep pixel art sharp when scaling up
  love.graphics.setDefaultFilter("nearest", "nearest")
  font = love.graphics.newFont(20)
  bigFont = love.graphics.newFont(48)

  images.player = love.graphics.newImage("sprites/player.png")
    -- load the animated coin strip
  images.coin = cupid.sprite("sprites/coin.png")
  images.slime = love.graphics.newImage("sprites/slime.png")
  images.heart = love.graphics.newImage("sprites/heart.png")
  images.speed = love.graphics.newImage("sprites/speed.png")
  images.heal = love.graphics.newImage("sprites/heal.png")
  images.nuke = love.graphics.newImage("sprites/nuke.png")
  images.trap = love.graphics.newImage("sprites/trap.png")
  images.chaser = love.graphics.newImage("sprites/chaser.png")

  sound.coin = love.audio.newSource("sfx/coin.wav", "static")
  sound.hurt = love.audio.newSource("sfx/hurt.wav", "static")

  music = love.audio.newSource("music/theme.wav", "stream")
  music:setLooping(true)
  music:setVolume(0.5)
  music:play()

  -- bind Space, Enter, and gamepad A to start/restart
  cupid.input.bind("start", {"space", "return", "pad:a"})
  --load saved high score (defaults to 0)
  best = cupid.load("best", 0)
  -- spawn an initial coin for the title screen
  placeCoin()
end

local function updatePlayer(dt)
    -- returns -1, 0 or 1 for arrows, WASD, and gamepads
    local dx = cupid.input.axis("left", "right") * player.speed * dt
    local dy = cupid.input.axis("up", "down") * player.speed * dt
    cupid.move(player, dx, dy, walls)

    if cupid.overlaps(player, coin) then
        score = score + 1
        play(sound.coin)
        placeCoin()
    --spawn another slime every 5 coins
    if score % 5 == 0 then
        addSlime()
    end
end
end
local function updateSlimes(dt)
    for _, slime in ipairs(slimes) do
        local hit = cupid.move(slime, slime.vx * dt, slime.vy * dt, walls)
        --bounce off walls by flipping velocity
        if hit.left or hit.right then
            slime.vx = -slime.vx
        end
        if hit.up or hit.down then
            slime.vy = -slime.vy
        end

            if hurtTime <= 0 and cupid.overlaps(player, slime) then
                hearts = hearts - 1
                hurtTime = 1.5
                play(sound.hurt)
            if hearts == 0 then
                state = "over"
                if score > best then
                    best = score
                    cupid.save("best", best)
                end
            end
        end
    end
end
local function updateItems(dt)
    if speedTime > 0 then
        speedTime = speedTime - dt
        if speedTime <= 0 then
            player.speed = 269
        end
    end

    if power then
        power.life = power.life - dt
        if cupid.overlaps(player, power) then
            usePower(power.kind)
            power = nil
        elseif power.life <= 0 then
            power = nil
        end
    else
        powerTimer = powerTimer - dt
        if powerTimer <= 0 then
            placePower()
            powerTimer = 5
        end
    end

    if trap then
        trap.life = trap.life - dt
        if cupid.overlaps(player, trap) then
            addSlime()
            trap = nil
        elseif trap.life <= 0 then
            trap = nil
        end
    else
        trapTimer = trapTimer - dt
        if trapTimer <= 0 then
            trap = itemSpot()
            trap.life = 12
            trapTimer = 7
        end
    end
end

local function updateChaser(dt)
    if not chaser and score >= nextChaser then
        repeat
            chaser = freeSpot(32, 32)
        until math.abs(chaser.x - player.x) + math.abs(chaser.y - player.y) > 350
    end
    if chaser then
        local dx, dy = player.x - chaser.x, player.y - chaser.y
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > 1 then
            chaser.x = chaser.x + dx / dist * 90 * dt
            chaser.y = chaser.y + dy / dist * 90 * dt
        end
        if hurtTime <= 0 and cupid.overlaps(player, chaser) then
            hearts = hearts - 1
            hurtTime = 1.5
            play(sound.hurt)
            if hearts == 0 then
                state = "over"
                if score > best then
                    best = score
                    cupid.save("best", best)
                end
            end
        end
    end
end

function love.update(dt)
  -- update cupid input state first each frame
  cupid.update(dt)
  time = time + dt

  hurtTime = hurtTime - dt
  if state == "play" then
    updatePlayer(dt)
    updateSlimes(dt)
    if state == "play" then
      updateItems(dt)
      updateChaser(dt)
    end
    if state == "play" and score >= 35 then
      state = "win"
      if score > best then
        best = score
        cupid.save("best", best)
      end
    end
  elseif cupid.input.pressed("start") then
    startGame()
  end
end

-- draw text horizontally centered across the window
local function drawCentered(text, y, f)
    love.graphics.setFont(f)
    love.graphics.printf(text, 0, y, WIDTH, "center")
end

function love.draw()
  -- clear fills the whole screen with one color.
  love.graphics.clear(0.55, 0.5, 0.7)

  -- draw walls
  love.graphics.setColor(0.25, 0.2, 0.35)
  for _, wall in ipairs(walls) do
    love.graphics.rectangle("fill", wall.x, wall.y, wall.w, wall.h)
  end

  -- reset color to white so sprites aren't tinted
  love.graphics.setColor(1, 1, 1)
  drawAnimated(images.coin, coin)
  if power then
    drawSprite(images[power.kind], power)
  end
  if trap then
    drawSprite(images.trap, trap)
  end
  if chaser then
    drawSprite(images.chaser, chaser)
  end
  for _, slime in ipairs(slimes) do
    drawSprite(images.slime, slime)
  end
  -- blink the player every 0.1s while invincible
  if hurtTime <= 0 or math.floor(hurtTime * 10) % 2 == 0 then
    drawSprite(images.player, player)
  end
  -- draw the score on the top wall
  love.graphics.setFont(font)
  love.graphics.print("Score: " .. score, 48, 9)
  for i = 1, hearts do
    drawSprite(images.heart, {x = WIDTH - 8 - 36 * i, y = 4, w = 32, h = 32})
  end

  -- draw title / game over screen
  if state ~= "play" then
    love.graphics.setColor(0.12, 0.1, 0.18)
    love.graphics.rectangle("fill", 120, 160, WIDTH - 240, 240)
    love.graphics.setColor(1, 1, 1)
  end
 if state == "title" then
      drawCentered("Coin Chase", 190, bigFont)
      drawCentered("Collect coins, and keep away from the slimes.", 270, font)
      drawCentered("arrow keys or WASD to move, press space to start", 300, font)
      drawCentered("Best: " .. best, 350, font)
 elseif state == "win" then
      drawCentered("You Win!", 190, bigFont)
      drawCentered("Score: " .. score, 270, font)
      drawCentered("press space to play again", 300, font)
      drawCentered("Best: " .. best, 350, font)
 elseif state == "over" then
      drawCentered("Game Over", 190, bigFont)
      drawCentered("Score: " .. score, 270, font)
      drawCentered("press space to play again", 300, font)
      drawCentered("Best: " .. best, 350, font)
    end
end
