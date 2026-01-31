local Scene = {}
Scene.__index = Scene

local becomingPaddles = {}
local scores = {}
local gameOver = false
local maxWins = 10
local alienScore = 0

local aliens = {
    -- {x = x, y = y, radius = r}
}
local alienSpawnTimer = 0
local alienSpawnInterval = 3.0
local alienDirection = 1
local formationX = nil
local formationStepX = nil
local formationMarginX = nil
local formationCols = 6
local bullets = {
    -- {x = x, y = y, radius = r, player = player}
}
local drops = {
    -- {x = x, y = y, ttl = t}
}
local dropChance = 0.25
local dropLifetime = 8.0
local playerScoreIndex = {}

local paddles = {
    --[[
    {
        player = player,
        x = x,
        y = y,
        size = size,
        team = "left" | "right",
    },
    ]]--
}

function Scene.new(game)
    local self = setmetatable({}, Scene)

    self.game = game

    return self
end

function Scene:update(dt)
    alienSpawnTimer = alienSpawnTimer - dt
    while alienSpawnTimer <= 0 do
        self:spawnAlienRow()
        alienSpawnTimer = alienSpawnTimer + alienSpawnInterval
    end

    local screenWidth = love.graphics.getWidth()
    local stepX = formationStepX
    local marginX = formationMarginX
    if not stepX or not marginX then
        local radius = math.max(16, screenWidth * 0.014)
        marginX = radius * 2
        local span = math.max(1, screenWidth - marginX * 2)
        local gapX = 0
        if formationCols > 1 then
            gapX = (span - formationCols * radius * 2) / (formationCols - 1)
        end
        stepX = radius * 2 + gapX
    end
    local maxRadius = 0
    for _, alien in ipairs(aliens) do
        maxRadius = math.max(maxRadius, alien.radius)
    end
    if maxRadius == 0 then
        maxRadius = math.max(16, screenWidth * 0.014)
    end

    local dx = alienDirection * 60 * dt
    for _, alien in ipairs(aliens) do
        alien.y = alien.y + 15 * dt
        alien.x = alien.x + dx
    end

    if formationX then
        local edgeMargin = -120
        formationX = formationX + dx
        local leftLimit = edgeMargin + maxRadius
        local rightLimit = screenWidth - edgeMargin - maxRadius - (formationCols - 1) * stepX
        if formationX < leftLimit then
            local correction = leftLimit - formationX
            formationX = leftLimit
            for _, alien in ipairs(aliens) do
                alien.x = alien.x + correction
            end
            alienDirection = 1
        elseif formationX > rightLimit then
            local correction = rightLimit - formationX
            formationX = rightLimit
            for _, alien in ipairs(aliens) do
                alien.x = alien.x + correction
            end
            alienDirection = -1
        end
    end

    local activePlayers = self.activePlayers or self.game.players

    for _, player in ipairs(activePlayers) do
        if player.mode == "face" then
            local leftX, leftY = 0, 0
            local hasInput = false

            if player.keyboardIndex then
                local mapping = self.game.keyboardMappings[player.keyboardIndex]
                if mapping then
                    if love.keyboard.isDown(mapping.left) then
                        leftX = leftX - 1
                    end
                    if love.keyboard.isDown(mapping.right) then
                        leftX = leftX + 1
                    end
                    if love.keyboard.isDown(mapping.up) then
                        leftY = leftY - 1
                    end
                    if love.keyboard.isDown(mapping.down) then
                        leftY = leftY + 1
                    end

                    if leftX ~= 0 or leftY ~= 0 then
                        local magnitude = math.sqrt(leftX * leftX + leftY * leftY)
                        leftX = leftX / magnitude
                        leftY = leftY / magnitude
                    end

                    hasInput = true
                end
            else
                local joystick = self.game:getJoystickByID(player.joystickID)
                if joystick and joystick:isConnected() then
                    leftX = joystick:getGamepadAxis("leftx")
                    leftY = joystick:getGamepadAxis("lefty")

                    if math.abs(leftX) < self.game.constants.JOYSTICK_DEADZONE then
                        leftX = 0
                    end
                    if math.abs(leftY) < self.game.constants.JOYSTICK_DEADZONE then
                        leftY = 0
                    end

                    hasInput = true
                end
            end

            if hasInput then
                local speed = 400
                player.position.x = player.position.x + leftX * speed * dt
                player.position.y = player.position.y + leftY * speed * dt

                local screenWidth = love.graphics.getWidth()
                local screenHeight = love.graphics.getHeight()
                player.position.x = math.max(self.game.constants.CIRCLE_RADIUS, math.min(screenWidth - self.game.constants.CIRCLE_RADIUS, player.position.x))
                player.position.y = math.max(self.game.constants.CIRCLE_RADIUS, math.min(screenHeight - self.game.constants.CIRCLE_RADIUS, player.position.y))

                for i = #drops, 1, -1 do
                    local drop = drops[i]
                    local dx = player.position.x - drop.x
                    local dy = player.position.y - drop.y
                    local distance = math.sqrt(dx * dx + dy * dy)
                    if distance < self.game.constants.CIRCLE_RADIUS + 16 then
                        table.remove(drops, i)
                        local index = playerScoreIndex[player]
                        if index then
                            scores[index] = math.min(scores[index] + 1, maxWins)
                            if scores[index] >= maxWins then
                                gameOver = true
                                player.wins = player.wins + 1
                            end
                        end
                        break
                    end
                end
            end
        elseif player.mode == "paddle" then
            local paddle = self:getPaddleForPlayer(player)
            if paddle then
                if becomingPaddles[player] then
                    local lerpSpeed = 10
                    player.position.x = player.position.x + (paddle.x - player.position.x) * lerpSpeed * dt
                    player.position.y = player.position.y + (paddle.y - player.position.y) * lerpSpeed * dt
                    if math.abs(player.position.x - paddle.x) < 5 and math.abs(player.position.y - paddle.y) < 5 then
                        becomingPaddles[player] = nil
                    end
                else
                    local leftX = 0
                    local hasInput = false

                    if player.keyboardIndex then
                        local mapping = self.game.keyboardMappings[player.keyboardIndex]
                        if mapping then
                            if love.keyboard.isDown(mapping.left) then
                                leftX = leftX - 1
                            end
                            if love.keyboard.isDown(mapping.right) then
                                leftX = leftX + 1
                            end
                            hasInput = true
                        end
                    else
                        local joystick = self.game:getJoystickByID(player.joystickID)
                        if joystick and joystick:isConnected() then
                            leftX = joystick:getGamepadAxis("leftx")

                            if math.abs(leftX) < self.game.constants.JOYSTICK_DEADZONE then
                                leftX = 0
                            end

                            hasInput = true
                        end
                    end

                    if hasInput then
                        local speed = 400
                        paddle.x = paddle.x + leftX * speed * dt

                        local screenWidth = love.graphics.getWidth()
                        paddle.x = math.max(paddle.size / 2, math.min(screenWidth - paddle.size / 2, paddle.x))
                    end
                end
            end
        end
    end

    for _, player in ipairs(activePlayers) do
        local collisionX = player.position.x
        local collisionY = player.position.y
        local collisionRadius = self.game.constants.CIRCLE_RADIUS
        if player.mode == "paddle" then
            local paddle = self:getPaddleForPlayer(player)
            if paddle then
                collisionX = paddle.x
                collisionY = paddle.y
                collisionRadius = paddle.size / 2
            end
        end

        for i = #aliens, 1, -1 do
            local alien = aliens[i]
            local dx = collisionX - alien.x
            local dy = collisionY - alien.y
            local distance = math.sqrt(dx * dx + dy * dy)
            if distance < collisionRadius + alien.radius then
                becomingPaddles[player] = player.mode == "face"
                player.mode = "paddle"
                local index = playerScoreIndex[player]
                if index then
                    scores[index] = 0
                end
                break
            end
        end
    end

    local screenHeight = love.graphics.getHeight()
    local paddleY = screenHeight - 40
    for i = #aliens, 1, -1 do
        local alien = aliens[i]
        if alien.y - alien.radius > paddleY + 20 then
            table.remove(aliens, i)
            alienScore = math.min(alienScore + 1, maxWins)
            if alienScore >= maxWins then
                gameOver = true
            end
        end
    end

    for i = #drops, 1, -1 do
        local drop = drops[i]
        drop.ttl = drop.ttl - dt
        if drop.ttl <= 0 then
            table.remove(drops, i)
        end
    end

    for i = #bullets, 1, -1 do
        local bullet = bullets[i]
        bullet.y = bullet.y - 500 * dt
        if bullet.y + bullet.radius < 0 then
            table.remove(bullets, i)
        else
            for j = #aliens, 1, -1 do
                local alien = aliens[j]
                local dx = bullet.x - alien.x
                local dy = bullet.y - alien.y
                local distance = math.sqrt(dx * dx + dy * dy)
                if distance < bullet.radius + alien.radius then
                    table.remove(bullets, i)
                    table.remove(aliens, j)
                    if math.random() < dropChance then
                        table.insert(drops, {
                            x = alien.x,
                            y = alien.y,
                            ttl = dropLifetime,
                        })
                    end
                    break
                end
            end
        end
    end
end

function Scene:draw()
    local activePlayers = self.activePlayers or self.game.players
    local aleonImg = self.game.images["aleon"]
    for _, alien in ipairs(aliens) do
        if aleonImg then
            local size = alien.radius * 2
            local scale = size / aleonImg:getWidth()
            love.graphics.setColor(1, 1, 1, 1)
            love.graphics.draw(aleonImg, alien.x - size / 2, alien.y - size / 2, 0, scale, scale)
        else
            love.graphics.setColor(0, 0, 0, 1)
            love.graphics.circle("fill", alien.x, alien.y, alien.radius)
            love.graphics.setColor(1, 1, 1, 1)
        end
    end

    for _, bullet in ipairs(bullets) do
        if bullet.player and bullet.player.colour then
            love.graphics.setColor(bullet.player.colour)
        else
            love.graphics.setColor(0, 0, 0, 1)
        end
        love.graphics.circle("fill", bullet.x, bullet.y, bullet.radius)
        love.graphics.setColor(1, 1, 1, 1)
    end

    local starImg = self.game.images["star"]
    if starImg then
        local starSize = 32
        local scale = starSize / starImg:getWidth()
        love.graphics.setColor(1, 0.85, 0, 1)
        for _, drop in ipairs(drops) do
            love.graphics.draw(starImg, drop.x - starSize / 2, drop.y - starSize / 2, 0, scale, scale)
        end
        love.graphics.setColor(1, 1, 1, 1)
    end

    for _, player in ipairs(activePlayers) do
        if player.mode == "face" or becomingPaddles[player] then
            self.game:drawPlayer(player)
        end
        if player.mode == "paddle" and not becomingPaddles[player] then
            local paddle = self:getPaddleForPlayer(player)
            if paddle then
                love.graphics.setColor(player.colour)
                love.graphics.rectangle("fill", paddle.x - paddle.size / 2, paddle.y - 10, paddle.size, 20)
                love.graphics.setColor(1, 1, 1, 1)
            end
        end
    end

    self:drawScore()
    self:drawAlienScore()
end

function Scene:drawScore()
    local starImg = self.game.images["star"]
    if not starImg then
        return
    end

    local screenWidth = love.graphics.getWidth()
    local starWidth = screenWidth * 0.029
    local starHeight = starWidth * (225 / 236)
    local margin = 10

    local scoredColor = {1, 0.72, 0, 1}
    local unscoredColor = {0.86, 0.81, 0.72, 1}

    local playerCount = #self.game.players
    if self.activePlayers then
        playerCount = #self.activePlayers
    end
    playerCount = math.max(1, playerCount)
    local rowWidth = maxWins * starWidth + (maxWins - 1) * 5
    local rowSpacingY = starHeight + 8

    for index = 1, playerCount do
        local score = scores[index] or 0
        local isRight = index % 2 == 0
        local row = math.floor((index - 1) / 2)
        local xStart = margin
        if isRight then
            xStart = screenWidth - margin - rowWidth
        end
        local y = margin + row * rowSpacingY

        for i = 1, maxWins do
            local x = xStart + (i - 1) * (starWidth + 5)
            if i <= score then
                love.graphics.setColor(scoredColor)
            else
                love.graphics.setColor(unscoredColor)
            end
            love.graphics.draw(starImg, x, y, 0, starWidth / starImg:getWidth(), starHeight / starImg:getHeight())
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function Scene:drawAlienScore()
    local starImg = self.game.images["star"]
    if not starImg then
        return
    end

    local screenWidth = love.graphics.getWidth()
    local screenHeight = love.graphics.getHeight()
    local starWidth = screenWidth * 0.029
    local starHeight = starWidth * (225 / 236)
    local margin = 10
    local totalWidth = maxWins * starWidth + (maxWins - 1) * 5
    local startX = (screenWidth - totalWidth) / 2
    local y = screenHeight - margin - starHeight

    local scoredColor = {1, 0.72, 0, 1}
    local unscoredColor = {0.86, 0.81, 0.72, 1}

    for i = 1, maxWins do
        local x = startX + (i - 1) * (starWidth + 5)
        if i <= alienScore then
            love.graphics.setColor(scoredColor)
        else
            love.graphics.setColor(unscoredColor)
        end
        love.graphics.draw(starImg, x, y, 0, starWidth / starImg:getWidth(), starHeight / starImg:getHeight())
    end

    love.graphics.setColor(1, 1, 1, 1)
end

function Scene:load()
    paddles = {}
    becomingPaddles = {}
    gameOver = false
    scores = {}
    alienScore = 0
    playerScoreIndex = {}
    self.activePlayers = {}
    for _, player in ipairs(self.game.players) do
        if player.mode == "locked" or player.active then
            player.active = true
            table.insert(self.activePlayers, player)
        else
            player.active = false
            player.mode = "idle"
        end
    end
    for _, player in ipairs(self.activePlayers) do
        table.insert(scores, 0)
        playerScoreIndex[player] = #scores
    end
    aliens = {}
    bullets = {}
    drops = {}
    alienSpawnTimer = 0
    alienDirection = 1
    formationX = nil
    formationStepX = nil
    formationMarginX = nil

    local screenWidth = love.graphics.getWidth()
    local screenHeight = love.graphics.getHeight()
    local paddleSize = math.max(80, screenWidth * 0.12)
    local spacing = screenWidth / (#self.activePlayers + 1)
    local index = 0

    for _, player in ipairs(self.activePlayers) do
        index = index + 1
        player.mode = "paddle"
        becomingPaddles[player] = true
        table.insert(paddles, {
            player = player,
            x = spacing * index,
            y = screenHeight - 40,
            size = paddleSize,
            team = "bottom",
        })
    end

end

function Scene:spawnAlienRow()
    local screenWidth = love.graphics.getWidth()
    local cols = formationCols
    local radius = math.max(16, screenWidth * 0.014)
    local marginX = radius * 2
    local span = math.max(1, screenWidth - marginX * 2)
    local gapX = 0
    if cols > 1 then
        gapX = (span - cols * radius * 2) / (cols - 1)
    end
    local stepX = radius * 2 + gapX
    local startX = marginX + radius
    if formationX then
        startX = formationX
    else
        formationX = startX
        formationStepX = stepX
        formationMarginX = marginX
    end
    local y = 40

    for col = 1, cols do
        local x = startX + (col - 1) * stepX
        table.insert(aliens, {x = x, y = y, radius = radius})
    end
end

function Scene:getPaddleForPlayer(player)
    for _, paddle in ipairs(paddles) do
        if paddle.player == player then
            return paddle
        end
    end
    return nil
end

function Scene:gamepadpressed(joystick, button, player)
    if button == "b" and gameOver then
        self.game:setScene(self.game.scenes.title)
        return
    end

    if button == "a" and not gameOver then
        if player.mode == "face" then
            player.mode = "paddle"
            becomingPaddles[player] = true
        elseif player.mode == "paddle" then
            player.mode = "face"
            local paddle = self:getPaddleForPlayer(player)
            if paddle then
                player.position.x = paddle.x
                player.position.y = paddle.y
            end
        end
    end

    if button == "b" and not gameOver and player.mode == "paddle" then
        local x = player.position.x
        local y = player.position.y
        local paddle = self:getPaddleForPlayer(player)
        if player.mode == "paddle" and paddle then
            x = paddle.x
            y = paddle.y - 16
        end
        table.insert(bullets, {
            x = x,
            y = y,
            radius = 4,
            player = player,
        })
    end
end

return Scene