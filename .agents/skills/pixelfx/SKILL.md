---
name: pixelfx
description: PixelFX에서 2D 게임의 거품·불꽃·충돌·획득·대시 효과를 찾고, 움직임과 색을 비교하거나 새 효과를 제작하고 투명 스프라이트 시트로 내보낼 때 사용해요. 손그림 게임에 어울리는 움직임 레퍼런스를 고를 때도 사용해요.
---

# PixelFX

요청에서 먼저 효과가 일어나는 순간과 움직임을 파악해요. 같은 불꽃이어도 계속 타는 횃불과 충돌 순간 튀는 불티는 재생 방식이 달라요. 영문 검색어와 반복 여부를 단서로 후보를 찾고, 실제 크기에서 시작·강조·소멸이 읽히는지 비교해요. 레퍼런스 조사라면 효과 ID, 원본 링크, 참고할 움직임을 전달해요. [갤러리](https://patch-gg.github.io/pixelfx/) · [분류별 카탈로그](https://github.com/patch-gg/pixelfx/blob/main/docs/CATALOG.md)

## 검색과 미리보기

로컬 렌더링에는 Node.js 18 이상을 사용해요. PixelFX 체크아웃이 있으면 재사용하고, 처음이면 게임 저장소 바깥의 작업 폴더에서 아래처럼 준비해요.

```sh
git clone https://github.com/patch-gg/pixelfx.git
cd pixelfx
```

아래 명령은 PixelFX 저장소 루트에서 실행해요. 검색 결과에서 고른 ID를 렌더러에 전달해요.

```sh
node tools/list.mjs frost
node tools/render.mjs ice/frost-nova
```

생성된 `records/ice/frost-nova/contact.png`를 열어 프레임 순서를 확인해요. 속도가 중요하면 갤러리에서 재생하거나 FFmpeg가 있는 환경에서 렌더 명령에 `--gif`를 붙여요. 색이나 퍼지는 모양을 조정할 때는 해당 `src/fx/<category>/<name>.js`의 옵션을 확인하고, 렌더러의 `--opts`로 바꿔 비교해요.

## 제작과 내보내기

- 새 효과를 만들 때는 가까운 효과의 소스와 제작 가이드를 읽어요. 반복 효과는 마지막 컷에서 처음으로 넘어가는 순간을, 일회성 효과는 끝난 자리에 잔상이 남는지를 재생해서 확인해요. [제작 가이드](https://github.com/patch-gg/pixelfx/blob/main/docs/AUTHORING.md)
- 스프라이트 시트가 필요하면 `node tools/render.mjs ice/frost-nova --sheet`를 실행해요. 같은 결과 폴더에 생긴 PNG와 JSON을 한 쌍으로 사용해요. Godot에서는 JSON의 프레임 영역·재생 속도·반복 여부를 보고 SpriteFrames를 구성하고, 효과의 기준점(pivot)을 실제 발생 위치에 맞춰요.
- 선택한 효과를 전달할 때는 원본 효과 ID와 바꾼 옵션을 함께 적어요. 움직임만 참고했다면 어떤 타이밍이나 궤적을 가져왔는지 적어요.

이 절차는 **patch-gg/pixelfx**의 공식 스킬과 도구를 참고해 정리했어요. 명령을 확인한 버전은 `5294518`이에요. [원본 스킬](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/skills/pixelfx/SKILL.md) · [LICENSE](https://github.com/patch-gg/pixelfx/blob/main/LICENSE) · [NOTICE](https://github.com/patch-gg/pixelfx/blob/main/NOTICE.md)
