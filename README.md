# 빙판 탈출 v0.1.0

다섯 펭귄을 미끄러뜨려 출구에 도착하는 세로 화면용 2D 퍼즐이에요. Godot 4.7.2에서 `project.godot`을 열고 **F5**를 누르면 실행돼요.

펭귄을 누르면 갈 수 있는 경로가 나타나요. 경로나 끝 칸을 누르면 그 끝까지 이동해요. 출구와 같은 기호의 펭귄이 출구 위에 멈추면 성공이에요. 여러 색이 모인 출구에는 어느 펭귄이든 들어갈 수 있어요.

반사판과 색이 같은 펭귄은 직진하고 다른 펭귄은 꺾여요. 여러 번 반사돼도 한 번 출발하면 1회예요. 하단의 **최소**는 이번 라운드 시작 위치에서 가능한 최단 횟수예요. 더 많이 움직여도 성공할 수 있어요. **힌트**를 누르면 지금 위치에서 최단 경로의 첫 수를 자동으로 둬요. 한 번 누를 때마다 펭귄 한 마리가 끝 칸까지 이동해요. ↺ 버튼을 누르면 이번 라운드의 시작 위치로 돌아가요.

5라운드 동안 같은 판을 사용하고, 앞 라운드를 끝낸 위치에서 다음 문제를 풀어요. 다섯 번째 출구에 도착하면 새 얼음판이 내려와요.

## 실행과 검증

macOS에서 프로젝트 폴더를 열고 다음 명령을 실행하세요.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --editor --import --quit
"$GODOT" --path .
```

규칙·탐색·라운드 테스트는 창 없이 실행돼요. iPad 화면 검사는 창을 열어 세로 해상도로 렌더링하고, 터치 입력을 확인한 뒤 캡처를 `tmp/`에 저장해요.

```sh
"$GODOT" --headless --path . --script tests/movement.gd
"$GODOT" --headless --path . --script tests/puzzles.gd
"$GODOT" --headless --path . --script tests/rounds.gd
"$GODOT" --headless --path . --script tests/hints.gd
for model in 11 13 air-11 air-13; do
    "$GODOT" --path . --script tests/tablet.gd -- "$model"
done
```

Android와 iOS 내보내기 프리셋은 플레이 장면과 게임 리소스를 묶어요. 기기 설치용 빌드에는 해당 플랫폼의 Godot 내보내기 템플릿과 개발 도구가 필요해요. iOS 기기에 설치할 때는 Xcode의 서명 설정도 필요해요.
