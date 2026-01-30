local Scene = {}
Scene.__index = Scene

local becomingPaddles = {}
local scores = {}
local gameOver = false
local maxWins = 10

local aliens = {
    -- {x = x, y = y, radius = r}
}
local bullets = {
    -- {x = x, y = y, radius = r, player = player}
}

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
    for _, alien in ipairs(aliens) do
        alien.y = alien.y + 40 * dt
    end

    for _, player in ipairs(self.game.players) do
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
                    break
                end
            end
        end
    end
end

function Scene:draw()
    for _, alien in ipairs(aliens) do
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.circle("fill", alien.x, alien.y, alien.radius)
        love.graphics.setColor(1, 1, 1, 1)
    end

    for _, bullet in ipairs(bullets) do
        love.graphics.setColor(0, 0, 0, 1)
        love.graphics.circle("fill", bullet.x, bullet.y, bullet.radius)
        love.graphics.setColor(1, 1, 1, 1)
    end

    for _, player in ipairs(self.game.players) do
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

    local playerCount = math.max(1, #self.game.players)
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

function Scene:load()
    paddles = {}
    becomingPaddles = {}
    gameOver = false
    scores = {}
    for i = 1, #self.game.players do
        scores[i] = 0
    end
    aliens = {}
    bullets = {}

    local screenWidth = love.graphics.getWidth()
    local screenHeight = love.graphics.getHeight()
    local paddleSize = math.max(80, screenWidth * 0.12)
    local spacing = screenWidth / (#self.game.players + 1)
    local index = 0

    for _, player in ipairs(self.game.players) do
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

    local rows = 3
    local cols = 8
    local radius = 16
    local gap = 18
    local startX = (screenWidth - (cols - 1) * (radius * 2 + gap)) / 2
    local startY = 40

    for row = 1, rows do
        for col = 1, cols do
            local x = startX + (col - 1) * (radius * 2 + gap)
            local y = startY + (row - 1) * (radius * 2 + gap)
            table.insert(aliens, {x = x, y = y, radius = radius})
        end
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
end

return Scene