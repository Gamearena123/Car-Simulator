@echo off
title Car Simulator Installer

set "INSTALLER=%~f0"
set "INSTALL_DIR=%APPDATA%\Car_Simulator"

echo ================================
echo       CAR SIMULATOR INSTALLER
echo ================================
echo.

py -m pip install pygame

if errorlevel 1 (
    echo.
    echo Installation failed!
    pause
    exit /b 1
)

if not exist "%INSTALL_DIR%" mkdir "%INSTALL_DIR%"

if errorlevel 1 (
    pause
    exit /b 1
)

if not exist "%INSTALL_DIR%\car_save.json" (
    (
        echo {
        echo     "coins": 0,
        echo     "owned_cars": [0],
        echo     "selected_car": 0
        echo }
    ) > "%INSTALL_DIR%\car_save.json"
)

powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=$env:INSTALLER; $d=$env:INSTALL_DIR; $s=[IO.File]::ReadAllText($p); $m='###PYTHON_'+'SOURCE###'; $i=$s.IndexOf($m); if($i -lt 0){exit 1}; $g=$s.Substring($i+$m.Length).TrimStart([char[]]@(13,10)); [IO.File]::WriteAllText((Join-Path $d 'GameSystem.py'),$g)"

if errorlevel 1 (
    pause
    exit /b 1
)

set "DESKTOP=%USERPROFILE%\Desktop"

(
    echo @echo off
    echo title Car Simulator
    echo cd /d "%%APPDATA%%\Car_Simulator"
    echo py GameSystem.py
    echo pause
) > "%DESKTOP%\Car Simulator Launcher.bat"

echo.
echo ================================
echo      INSTALLATION COMPLETED!
echo ================================
echo.
echo Your game is ready!
echo.

timeout /t 3 >nul
del "%~f0"
goto :eof

###PYTHON_SOURCE###
import pygame
import random
import sys
import json
import os

pygame.init()

# SCREEN
screen = pygame.display.set_mode((0, 0), pygame.FULLSCREEN)
WIDTH, HEIGHT = screen.get_size()
pygame.display.set_caption("Car Simulator")
clock = pygame.time.Clock()

# COLOURS
WHITE = (255, 255, 255)
BLACK = (0, 0, 0)
GREY = (65, 65, 65)
DARK_GREY = (35, 35, 35)
YELLOW = (255, 220, 0)
RED = (220, 30, 30)
BLUE = (30, 100, 255)
GREEN = (30, 140, 45)
GOLD = (255, 190, 0)
PURPLE = (150, 50, 220)

ENEMY_COLOURS = [
    (230, 35, 35), (255, 130, 0), (0, 190, 220),
    (235, 70, 170), (80, 210, 90), (245, 210, 30),
    (145, 75, 220), (235, 235, 235)
]

# SAVE FILE
SAVE_FILE = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "car_save.json"
)

# ROAD
ROAD_WIDTH = int(WIDTH * 0.55)
ROAD_LEFT = (WIDTH - ROAD_WIDTH) // 2
ROAD_RIGHT = ROAD_LEFT + ROAD_WIDTH
LANE_COUNT = 4
LANE_WIDTH = ROAD_WIDTH // LANE_COUNT

# PLAYER
CAR_WIDTH = int(WIDTH * 0.055)
CAR_HEIGHT = int(HEIGHT * 0.15)

player = pygame.Rect(
    WIDTH // 2 - CAR_WIDTH // 2,
    HEIGHT - CAR_HEIGHT - 40,
    CAR_WIDTH, CAR_HEIGHT
)

player_speed = WIDTH * 0.8

# NINE CARS
cars = [
    {"name": "Starter Car", "price": 0, "max_speed": 50, "colour": BLUE},
    {"name": "Car 2", "price": 25, "max_speed": 100, "colour": RED},
    {"name": "Car 3", "price": 50, "max_speed": 150, "colour": YELLOW},
    {"name": "Car 4", "price": 75, "max_speed": 200, "colour": PURPLE},
    {"name": "Car 5", "price": 100, "max_speed": 250, "colour": (0, 190, 220)},
    {"name": "Car 6", "price": 125, "max_speed": 300, "colour": (255, 130, 0)},
    {"name": "Car 7", "price": 150, "max_speed": 350, "colour": (235, 70, 170)},
    {"name": "Car 8", "price": 175, "max_speed": 400, "colour": (80, 210, 90)},
    {"name": "Car 9", "price": 200, "max_speed": 450, "colour": WHITE}
]


# LOAD SAVE
def load_save():
    try:
        with open(SAVE_FILE, "r") as file:
            data = json.load(file)

        saved_coins = max(0, int(data.get("coins", 0)))
        owned = data.get("owned_cars", [0])

        if not isinstance(owned, list):
            owned = [0]

        owned = [
            int(i) for i in owned
            if str(i).isdigit() and 0 <= int(i) < len(cars)
        ]

        if 0 not in owned:
            owned.append(0)

        selected = int(data.get("selected_car", 0))

        if selected not in owned:
            selected = 0

        return saved_coins, owned, selected

    except (OSError, ValueError, TypeError, json.JSONDecodeError):
        return 0, [0], 0


total_coins, owned_cars, selected_car = load_save()


# SAVE GAME
def save_game():
    data = {
        "coins": total_coins,
        "owned_cars": owned_cars,
        "selected_car": selected_car
    }

    try:
        with open(SAVE_FILE, "w") as file:
            json.dump(data, file, indent=4)
    except OSError:
        print("Could not save game!")


# SELECTED CAR
MAX_SPEED = cars[selected_car]["max_speed"]
CAR_COLOUR = cars[selected_car]["colour"]

# SPEED
MIN_SPEED = 5
game_speed = MIN_SPEED
ACCELERATION = 3.0
BRAKING = 10.0

# GAME VARIABLES
score = 0
game_over = False
shop_open = False
started = False

play_button_rect = pygame.Rect(0, 0, 0, 0)
shop_card_rects = []

road_offset = 0
enemy_timer = 0
coin_timer = 0

enemies = []
coins = []

# FONTS
font = pygame.font.SysFont("Arial", 30, bold=True)
big_font = pygame.font.SysFont("Arial", 65, bold=True)
small_font = pygame.font.SysFont("Arial", 22)
shop_font = pygame.font.SysFont("Arial", 25, bold=True)


# TEXT
def draw_text(text, font_used, colour, x, y):
    image = font_used.render(str(text), True, colour)
    screen.blit(image, (x, y))


def draw_centered(text, font_used, colour, y):
    image = font_used.render(str(text), True, colour)
    screen.blit(
        image,
        (WIDTH // 2 - image.get_width() // 2, y)
    )


# DRAW CAR
def draw_car(rect, colour, enemy=False):
    pygame.draw.rect(screen, colour, rect, border_radius=12)

    # WINDOWS
    pygame.draw.rect(
        screen, (130, 210, 240),
        (
            rect.x + int(rect.width * 0.18),
            rect.y + int(rect.height * 0.17),
            int(rect.width * 0.64),
            int(rect.height * 0.25)
        ),
        border_radius=6
    )

    pygame.draw.rect(
        screen, (70, 140, 180),
        (
            rect.x + int(rect.width * 0.2),
            rect.y + int(rect.height * 0.55),
            int(rect.width * 0.6),
            int(rect.height * 0.15)
        ),
        border_radius=5
    )

    # WHEELS
    wheel_width = max(5, int(rect.width * 0.13))
    wheel_height = max(10, int(rect.height * 0.2))

    for y in (
        rect.y + int(rect.height * 0.18),
        rect.bottom - int(rect.height * 0.35)
    ):
        pygame.draw.rect(
            screen, BLACK,
            (rect.x - wheel_width // 2, y,
             wheel_width, wheel_height)
        )

        pygame.draw.rect(
            screen, BLACK,
            (rect.right - wheel_width // 2, y,
             wheel_width, wheel_height)
        )

    # LIGHTS
    if enemy:
        light_colour = YELLOW
        light_y = rect.bottom - 12
    else:
        light_colour = RED
        light_y = rect.y + 5

    pygame.draw.rect(
        screen, light_colour,
        (rect.x + 5, light_y, 10, 7)
    )
    pygame.draw.rect(
        screen, light_colour,
        (rect.right - 15, light_y, 10, 7)
    )


# DRAW COIN
def draw_coin(coin):
    radius = coin.width // 2

    pygame.draw.circle(screen, GOLD, coin.center, radius)
    pygame.draw.circle(screen, (255, 230, 80), coin.center, radius - 4)
    pygame.draw.circle(screen, GOLD, coin.center, radius - 8)


# DRAW GAMEPLAY ROAD
def draw_road():
    screen.fill(GREEN)

    pygame.draw.rect(
        screen, GREY,
        (ROAD_LEFT, 0, ROAD_WIDTH, HEIGHT)
    )

    pygame.draw.rect(
        screen, WHITE,
        (ROAD_LEFT, 0, 8, HEIGHT)
    )

    pygame.draw.rect(
        screen, WHITE,
        (ROAD_RIGHT - 8, 0, 8, HEIGHT)
    )

    dash_height = 65
    gap = 45
    cycle = dash_height + gap

    for lane in range(1, LANE_COUNT):
        x = ROAD_LEFT + lane * LANE_WIDTH
        y = -cycle

        while y < HEIGHT + cycle:
            pygame.draw.rect(
                screen, WHITE,
                (x - 4, int(y + road_offset), 8, dash_height)
            )
            y += cycle


# SPAWN ENEMY
def spawn_enemy():
    lanes = list(range(LANE_COUNT))
    random.shuffle(lanes)

    available_colours = [
        colour for colour in ENEMY_COLOURS
        if colour != CAR_COLOUR
    ]

    for lane in lanes:
        x = (
            ROAD_LEFT + lane * LANE_WIDTH
            + LANE_WIDTH // 2 - CAR_WIDTH // 2
        )

        new_enemy = pygame.Rect(
            x, -CAR_HEIGHT - 20,
            CAR_WIDTH, CAR_HEIGHT
        )

        safe = True

        for coin in coins:
            if new_enemy.inflate(10, 10).colliderect(
                coin.inflate(10, 10)
            ):
                safe = False
                break

        for enemy in enemies:
            if new_enemy.inflate(10, 10).colliderect(
                enemy["rect"].inflate(10, 10)
            ):
                safe = False
                break

        if safe:
            enemies.append({
                "rect": new_enemy,
                "colour": random.choice(available_colours)
            })
            return


# SPAWN COIN
def spawn_coin():
    coin_size = max(20, int(CAR_WIDTH * 0.4))
    lanes = list(range(LANE_COUNT))
    random.shuffle(lanes)

    for lane in lanes:
        x = (
            ROAD_LEFT + lane * LANE_WIDTH
            + LANE_WIDTH // 2 - coin_size // 2
        )

        new_coin = pygame.Rect(
            x, -coin_size - 10,
            coin_size, coin_size
        )

        safe = True

        for enemy in enemies:
            if new_coin.inflate(10, 10).colliderect(
                enemy["rect"].inflate(10, 10)
            ):
                safe = False
                break

        if safe:
            for coin in coins:
                if new_coin.inflate(15, 15).colliderect(coin):
                    safe = False
                    break

        if safe:
            coins.append(new_coin)
            return


# SELECT CAR
def select_car(index):
    global selected_car, MAX_SPEED, CAR_COLOUR, game_speed

    selected_car = index
    MAX_SPEED = cars[index]["max_speed"]
    CAR_COLOUR = cars[index]["colour"]
    game_speed = min(game_speed, MAX_SPEED)

    save_game()


# BUY OR EQUIP
def buy_or_select_car(index):
    global total_coins

    car = cars[index]

    if index in owned_cars:
        select_car(index)

    elif total_coins >= car["price"]:
        total_coins -= car["price"]
        owned_cars.append(index)
        select_car(index)
        save_game()


# RESET GAME
def reset_game():
    global score, game_over, game_speed
    global enemies, coins, enemy_timer, coin_timer, road_offset

    score = 0
    game_over = False
    game_speed = MIN_SPEED

    enemies = []
    coins = []

    enemy_timer = 0
    coin_timer = 0
    road_offset = 0

    player.x = WIDTH // 2 - CAR_WIDTH // 2
    player.y = HEIGHT - CAR_HEIGHT - 40


# CONTROLS PANEL — GAMEPLAY ONLY
def draw_controls():
    panel_width = 250
    line_height = 30
    padding = 15

    controls = [
        ("CONTROLS", YELLOW),
        ("A - Left", WHITE),
        ("D - Right", WHITE),
        ("S - Brake", WHITE),
        ("R - Restart", WHITE),
        ("E - Shop", GOLD)
    ]

    panel_height = (len(controls) + 1) * line_height + padding * 2
    panel_x = WIDTH - panel_width - 20
    panel_y = HEIGHT - panel_height - 20

    panel = pygame.Rect(
        panel_x, panel_y,
        panel_width, panel_height
    )

    pygame.draw.rect(
        screen, DARK_GREY, panel, border_radius=12
    )

    for i, (label, colour) in enumerate(controls):
        image = small_font.render(label, True, colour)

        screen.blit(
            image,
            (
                panel.centerx - image.get_width() // 2,
                panel.y + padding + i * line_height
            )
        )

    esc_image = small_font.render("ESC", True, WHITE)
    exit_image = small_font.render("Exit Game", True, RED)

    total_width = (
        esc_image.get_width() + 12 + exit_image.get_width()
    )

    start_x = panel.centerx - total_width // 2
    text_y = panel.y + padding + len(controls) * line_height

    screen.blit(esc_image, (start_x, text_y))
    screen.blit(
        exit_image,
        (start_x + esc_image.get_width() + 12, text_y)
    )


# TITLE SCREEN TRAFFIC
# These cars are separate from gameplay traffic.
MENU_DASH_OFFSET = 0.0
menu_traffic = []

MENU_CAR_WIDTH = max(25, int(CAR_WIDTH * 0.78))
MENU_CAR_HEIGHT = max(40, int(CAR_HEIGHT * 0.78))

for lane, colour, speed, start_y in [
    (0, RED, 150, -MENU_CAR_HEIGHT),
    (1, BLUE, 180, HEIGHT * 0.30),
    (2, YELLOW, 160, -MENU_CAR_HEIGHT * 3),
    (3, PURPLE, 190, HEIGHT * 0.62),
]:
    lane_center = (
        ROAD_LEFT + lane * LANE_WIDTH + LANE_WIDTH // 2
    )

    menu_traffic.append({
        "rect": pygame.Rect(
            lane_center - MENU_CAR_WIDTH // 2,
            int(start_y),
            MENU_CAR_WIDTH,
            MENU_CAR_HEIGHT
        ),
        "colour": colour,
        "speed": speed
    })


def update_menu_traffic(dt):
    global MENU_DASH_OFFSET

    MENU_DASH_OFFSET = (MENU_DASH_OFFSET + 170 * dt) % 110

    for traffic_car in menu_traffic:
        rect = traffic_car["rect"]
        rect.y += int(traffic_car["speed"] * dt)

        if rect.top > HEIGHT:
            rect.bottom = -random.randint(80, 260)


# DRAW TITLE SCREEN
def draw_start_screen():
    global play_button_rect

    # SAME ROAD AS GAMEPLAY
    screen.fill(GREEN)

    pygame.draw.rect(
        screen, GREY,
        (ROAD_LEFT, 0, ROAD_WIDTH, HEIGHT)
    )

    # ROAD EDGES
    pygame.draw.rect(
        screen, WHITE,
        (ROAD_LEFT, 0, 8, HEIGHT)
    )

    pygame.draw.rect(
        screen, WHITE,
        (ROAD_RIGHT - 8, 0, 8, HEIGHT)
    )

    # FOUR LANES
    dash_height = 65
    gap = 45
    cycle = dash_height + gap

    for lane in range(1, LANE_COUNT):
        x = ROAD_LEFT + lane * LANE_WIDTH
        y = -cycle

        while y < HEIGHT + cycle:
            pygame.draw.rect(
                screen, WHITE,
                (x - 4, int(y + MENU_DASH_OFFSET), 8, dash_height)
            )
            y += cycle

    # MENU CARS — CLIPPED TO ROAD
    old_clip = screen.get_clip()

    screen.set_clip(
        pygame.Rect(ROAD_LEFT + 8, 0, ROAD_WIDTH - 16, HEIGHT)
    )

    for traffic_car in menu_traffic:
        draw_car(
            traffic_car["rect"],
            traffic_car["colour"],
            True
        )

    screen.set_clip(old_clip)

    # TITLE
    title_font = pygame.font.SysFont(
        "Arial", max(38, int(WIDTH * 0.085)),
        bold=True, italic=True
    )

    car_title = title_font.render("CAR", True, (255, 125, 35))
    sim_title = title_font.render("SIMULATOR", True, (245, 25, 40))

    total_title_width = (
        car_title.get_width() + sim_title.get_width() + 18
    )

    title_x = (WIDTH - total_title_width) // 2
    title_y = int(HEIGHT * 0.105)

    screen.blit(car_title, (title_x, title_y))
    screen.blit(
        sim_title,
        (title_x + car_title.get_width() + 18, title_y)
    )

    # PLAY BUTTON
    button_width = min(int(WIDTH * 0.44), 360)
    button_height = max(72, int(HEIGHT * 0.16))

    play_button_rect = pygame.Rect(
        WIDTH // 2 - button_width // 2,
        int(HEIGHT * 0.46),
        button_width,
        button_height
    )

    pygame.draw.ellipse(
        screen, BLACK,
        play_button_rect.inflate(8, 8)
    )

    pygame.draw.ellipse(
        screen, (30, 180, 75),
        play_button_rect
    )

    play_font = pygame.font.SysFont(
        "Arial", max(34, int(button_height * 0.48)),
        bold=True, italic=True
    )

    play_text = play_font.render("PLAY", True, BLACK)

    screen.blit(
        play_text,
        play_text.get_rect(center=play_button_rect.center)
    )


# CAR SHOP
def draw_shop():
    global shop_card_rects

    shop_card_rects = []

    overlay = pygame.Surface((WIDTH, HEIGHT))
    overlay.set_alpha(235)
    overlay.fill(BLACK)
    screen.blit(overlay, (0, 0))

    draw_centered("CAR SHOP", big_font, GOLD, 20)
    draw_centered(
        f"Your Coins: {total_coins}",
        font, YELLOW, 92
    )

    columns = 3
    gap_x = 16
    gap_y = 12

    card_width = min(
        330,
        (WIDTH - 70 - gap_x * 2) // columns
    )

    card_height = min(
        205,
        max(125, (HEIGHT - 190 - gap_y * 2) // 3)
    )

    grid_width = card_width * columns + gap_x * 2
    start_x = (WIDTH - grid_width) // 2

    grid_height = card_height * 3 + gap_y * 2
    start_y = max(125, (HEIGHT - grid_height) // 2 - 5)

    for i, car in enumerate(cars):
        row, col = divmod(i, columns)

        x = start_x + col * (card_width + gap_x)
        y = start_y + row * (card_height + gap_y)

        card = pygame.Rect(
            x, y, card_width, card_height
        )

        shop_card_rects.append(card)

        pygame.draw.rect(
            screen, DARK_GREY, card, border_radius=13
        )

        pygame.draw.rect(
            screen, car["colour"], card,
            3, border_radius=13
        )

        name = shop_font.render(car["name"], True, WHITE)

        screen.blit(
            name,
            (card.centerx - name.get_width() // 2, y + 7)
        )

        preview = pygame.Rect(
            card.centerx - 22, y + 38,
            44, 64
        )

        draw_car(preview, car["colour"])

        speed_text = small_font.render(
            f"Max speed: {car['max_speed']}",
            True, YELLOW
        )

        screen.blit(
            speed_text,
            (
                card.centerx - speed_text.get_width() // 2,
                y + card_height - 63
            )
        )

        if i == selected_car:
            status = "EQUIPPED"
            status_colour = GREEN

        elif i in owned_cars:
            status = "EQUIP"
            status_colour = (80, 200, 255)

        else:
            status = f"BUY - {car['price']} coins"
            status_colour = GOLD

        status_text = small_font.render(
            status, True, status_colour
        )

        screen.blit(
            status_text,
            (
                card.centerx - status_text.get_width() // 2,
                y + card_height - 35
            )
        )

    draw_centered(
        "CLICK A CAR TO BUY OR EQUIP IT",
        font, WHITE,
        min(HEIGHT - 75, start_y + grid_height + 8)
    )

    draw_centered(
        "Press E to return to the game",
        small_font, YELLOW, HEIGHT - 38
    )


# MAIN GAME LOOP
running = True

while running:
    dt = min(clock.tick(60) / 1000.0, 0.05)

    for event in pygame.event.get():

        if event.type == pygame.QUIT:
            running = False

        if event.type == pygame.KEYDOWN:

            if event.key == pygame.K_ESCAPE:
                running = False

            if started and event.key == pygame.K_e and not game_over:
                shop_open = not shop_open

            if (
                started and not shop_open
                and event.key == pygame.K_r and game_over
            ):
                reset_game()

        if event.type == pygame.MOUSEBUTTONDOWN and event.button == 1:

            if not started:
                if play_button_rect.collidepoint(event.pos):
                    started = True

            elif shop_open:
                for car_index, card_rect in enumerate(shop_card_rects):
                    if card_rect.collidepoint(event.pos):
                        buy_or_select_car(car_index)
                        break

    keys = pygame.key.get_pressed()

    if started and not game_over and not shop_open:

        # ACCELERATION AND BRAKING
        if keys[pygame.K_s]:
            game_speed = max(
                MIN_SPEED,
                game_speed - BRAKING * dt
            )
        else:
            game_speed = min(
                MAX_SPEED,
                game_speed + ACCELERATION * dt
            )

        # WORLD SPEED
        world_speed = game_speed * 30

        # PLAYER STEERING
        steering = player_speed * dt

        if keys[pygame.K_a]:
            player.x -= int(steering)

        if keys[pygame.K_d]:
            player.x += int(steering)

        # KEEP PLAYER ON ROAD
        player.left = max(
            player.left, ROAD_LEFT + 10
        )

        player.right = min(
            player.right, ROAD_RIGHT - 10
        )

        # ROAD MOVEMENT
        road_offset = (
            road_offset + world_speed * dt
        ) % 110

        # ENEMY SPAWNING
        enemy_timer += dt

        spawn_interval = max(
            0.55,
            1.5 - game_speed * 0.002
        )

        if enemy_timer >= spawn_interval:
            spawn_enemy()
            enemy_timer = 0

        # COIN SPAWNING
        coin_timer += dt

        if coin_timer >= 1.3:
            spawn_coin()
            coin_timer = 0

        # ENEMY MOVEMENT
        for enemy in enemies[:]:
            enemy_rect = enemy["rect"]
            enemy_rect.y += int(world_speed * dt)

            if enemy_rect.top > HEIGHT:
                enemies.remove(enemy)
                score += 1

            elif player.colliderect(enemy_rect):
                game_over = True

        # COIN MOVEMENT
        for coin in coins[:]:
            coin.y += int(world_speed * dt)

            if player.colliderect(coin):
                total_coins += 1
                coins.remove(coin)
                save_game()

            elif coin.top > HEIGHT:
                coins.remove(coin)

    # DRAW TITLE SCREEN
    if not started:
        update_menu_traffic(dt)
        draw_start_screen()

    else:
        # DRAW GAMEPLAY
        draw_road()

        for coin in coins:
            draw_coin(coin)

        for enemy in enemies:
            draw_car(
                enemy["rect"],
                enemy["colour"],
                True
            )

        draw_car(player, CAR_COLOUR)

        # SCORE
        draw_text(
            f"Score: {score}",
            font, WHITE, 25, 20
        )

        # SPEED
        draw_text(
            f"Speed: {int(game_speed)} / {MAX_SPEED}",
            font, WHITE, 25, 60
        )

        # COINS
        draw_text(
            f"Coins: {total_coins}",
            font, GOLD, 25, 100
        )

        # CONTROLS PANEL — ONLY IN GAMEPLAY
        draw_controls()

        # GAME OVER
        if game_over:
            overlay = pygame.Surface((WIDTH, HEIGHT))
            overlay.set_alpha(180)
            overlay.fill(BLACK)
            screen.blit(overlay, (0, 0))

            draw_centered(
                "GAME OVER",
                big_font, RED, HEIGHT // 2 - 130
            )

            draw_centered(
                f"Final Score: {score}",
                font, WHITE, HEIGHT // 2 - 40
            )

            draw_centered(
                f"Coins: {total_coins}",
                font, GOLD, HEIGHT // 2 + 5
            )

            draw_centered(
                "Press R to Restart",
                font, YELLOW, HEIGHT // 2 + 65
            )

        # SHOP
        if shop_open:
            draw_shop()

    pygame.display.flip()


# SAVE BEFORE EXIT
save_game()

pygame.quit()
sys.exit()