# 고도용 소프트 마스크와 MSDF 텍스트

고도 4 UI를 위한 작은 애드온 두 개입니다. 하나만 써도 되고, 둘을 함께 써도 됩니다.

| 애드온 | 하는 일 |
|---|---|
| [`zaffre_soft_mask`](addons/zaffre_soft_mask) | `Control` 노드를 둥근 사각형, 타원, 구멍, 그림 모양으로 자릅니다. 가장자리는 매끄럽거나 흐릿하게. 리퀴드 글래스 패널도 그립니다 |
| [`zaffre_msdf_text`](addons/zaffre_msdf_text) | 어떤 크기에서도 또렷한 텍스트를 그립니다. 외곽선, 그림자, 움직이는 빛 효과, 리치 텍스트, 줄 안의 그림과 링크까지 텍스트마다 드로우 콜 하나로 |

- **매끄러운 마스크 가장자리.** 고도에서 UI를 `clip_contents`로 자르면 각진 가장자리의 똑바른 사각형이 되고, `clip_children`으로 자르면 부모가 그린 모양 안에 자식이 갇히지만 부모마다 드로우 콜이 하나 늘고 가장자리는 많아야 10 px만 부드러워집니다. 소프트 마스크는 모양을 수식으로 그리므로 아무리 키우거나 돌려도 가장자리는 화면 1픽셀 폭이고 원하는 만큼 흐리게 할 수도 있으며, 마스크를 움직여도 머티리얼이 바뀌지 않아 아래 항목들의 배칭이 유지됩니다.
- **어떤 스타일이든 머티리얼 하나.** 색, 크기, 외곽선, 그림자, 글로우가 모두 메시 하나의 정점에 실리므로, 한 폰트로 쓴 텍스트 하나는 스타일이 아무리 섞여도 한 번에 그려집니다. 다만 텍스트마다 드로우 콜이 하나씩 듭니다. 고도는 여러 `Label`을 한 번에 묶어 그리지만 이 텍스트들은 묶지 않습니다([측정](#고도-기본-노드와-비교)).
- **소프트 마스크와의 연동.** 두 애드온을 모두 설치하면 텍스트도 다른 것들처럼 잘립니다. 설정할 것은 없습니다. 텍스트 셰이더가 실행 중에 마스크 애드온을 찾습니다.
- **폰트 굽기 없음.** 아틀라스는 고도 자신의 MSDF 아틀라스로, 쓰이는 글자에 대해 그때그때 만들어집니다. 미리 구울 것도, 텍스트가 바뀌었다고 다시 구울 것도 없습니다.
- **셰이핑은 고도가.** `TextServer`가 텍스트를 배치하므로 아랍 문자는 이어지고, 발음 기호는 폰트가 두는 자리에 놓이며, 오른쪽에서 왼쪽으로 쓰는 글이 왼쪽에서 오른쪽으로 쓰는 글과 섞이고, 줄바꿈은 유니코드 규칙을 따릅니다. 이 애드온은 그 결과를 메시로 옮길 뿐입니다.

고도의 `Label`과 `RichTextLabel`에는 입력 필드, 자동 크기 조절, 표, 자체 텍스트 효과, 더 많은 태그가 있습니다. 그런 것이 필요하면 그쪽을 쓰세요. 이 애드온은 확대되거나, 움직이거나, 외곽선이 있거나, 빛나거나, 소프트 마스크에 잘리는 텍스트를 위한 것입니다.

두 애드온 모두 세 렌더러 전부에서 시험을 통과하지만, GPU는 모두 소프트웨어였고 휴대폰에서는 돌려 보지 않았습니다. [시험 환경](#시험-환경)에 무엇을 시험했고 무엇을 시험하지 않았는지 적어 두었습니다.

[English](README.md)

## 설치

고도 4.8 이상이 필요합니다.

1. `addons/zaffre_soft_mask`와 `addons/zaffre_msdf_text`를 프로젝트의 `addons` 폴더에 복사합니다. 하나만 가져가도 됩니다.
2. **프로젝트 > 프로젝트 설정 > 플러그인**에서 복사한 것을 켭니다.

폴더 이름은 그대로 두세요. 텍스트 셰이더는 `res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc`를 그 경로로 찾으며, 이름이 다르면 마스크를 찾지 못합니다.

### AI 코딩 에이전트용 스킬

[`skills/godot-softmask-msdf`](skills/godot-softmask-msdf)는 클로드 코드 같은 AI 코딩 에이전트가 두 애드온을 올바르게 쓰도록 돕는 에이전트 스킬입니다. 모든 속성과 그 기본값, API의 모양, 외곽선 폭의 한계, `clip_contents`나 `Label`, `RichTextLabel` 대신 무엇을 쓸지가 들어 있습니다. 프로젝트의 `.claude/skills/`에 폴더를 복사하면 클로드 코드가 필요할 때 읽습니다. 스킬을 읽는 다른 에이전트는 그쪽 스킬 폴더에 복사하세요.

## 소프트 마스크

![줄무늬와 외곽선 글자 위의 소프트 마스크 여덟 개: 모서리마다 다른 반지름, 흐릿한 가장자리, 타원, 구멍, 별 그림, 같은 별을 흐리게 한 것, 흐린 사각형 안에 겹친 타원, 돌린 마스크](docs/softmask.png)

**SoftMask** 노드를 두고 그 아래에 UI를 넣습니다. 아래의 모든 것이 그 모양으로 잘립니다. 나중에 넣은 노드도 마찬가지입니다.

```gdscript
var mask := SoftMask.new()
mask.size = Vector2(320, 200)
mask.radius = 40.0                            # 알약이나 원은 SoftMask.PILL
mask.edge_blur = 24.0                         # 가장자리에서 안쪽으로 번집니다
mask.per_corner = true
mask.corner_radii = Vector4(40, 40, 0, 0)     # 왼쪽 위, 오른쪽 위, 오른쪽 아래, 왼쪽 아래
mask.shape = SoftMask.MaskShape.ELLIPSE
mask.texture = star                           # 모양에 그림을 곱합니다
mask.texture_blur = 12.0
mask.invert = true                            # 바깥쪽만 남깁니다
add_child(mask)
mask.add_child(panel)
```

- 모양이 수식이므로 아무리 키우거나 돌려도 가장자리는 화면 1픽셀 폭입니다.
- 같은 마스크 짝 아래의 항목들은 머티리얼 하나를 함께 쓰므로 배칭이 유지됩니다. 마스크를 움직이거나 모양을 바꿔도 머티리얼은 그대로이고, 작은 표 텍스처만 다시 써집니다.
- 마스크는 별도 뷰포트를 쓰지 않습니다. 흐린 그림만 작은 뷰포트를 하나 받아 한 번 구워지고, 그림이나 크기가 바뀔 때만 다시 구워집니다.
- 마스크는 두 겹까지 겹치고(안쪽 둘이 적용됩니다), 한 번에 63개까지 켤 수 있습니다.
- 자기 머티리얼이 없는 노드는 그대로 잘립니다. `Panel`, `ColorRect`, `TextureRect`, `NinePatchRect`, `Sprite2D`, `Button`, `MsdfText` 등. 자기 셰이더를 가진 노드는 그 셰이더를 그대로 두며, 그 셰이더가 마스크 파일을 포함하면 잘립니다(아래).

### 리퀴드 글래스

![모양대로 잘린 한국어 글이 든 유리 카드, 뒤의 글자를 키우고 색을 가르는 흐린 렌즈, 서리 낀 알약, 둥근 유리 버튼 셋이 줄무늬와 원과 큰 글자 위에 있는 모습](docs/liquid-glass.png)

리퀴드 글래스 패널은 뒤에 있는 것을 가장자리에서 휩니다. 흐리게 하거나, 휘는 곳에서 색을 갈라지게 할 수도 있습니다. 유니티판과 달리 화면을 읽으므로, 뒤에 무엇이 있든 휘며 그림을 따로 지정할 필요가 없습니다.

```gdscript
var glass := LiquidGlass.new()
glass.size = Vector2(360, 230)
glass.radius = LiquidGlass.PILL
glass.bevel = 44.0                            # 휘는 가장자리의 폭
glass.refraction = 80.0                       # 경계에서 뒤의 것이 밀리는 거리, 패널 자신의 픽셀로
glass.blur = 3.0                              # 화면 복사본의 밉 단계. 하나마다 두 배
glass.dispersion = 0.4                        # 휘는 곳에서 색이 갈라지는 정도
glass.tint = Color(1, 1, 1, 0.08)
add_child(glass)
```

- 그리기 직전에 화면을 백 버퍼로 복사합니다. `blur`가 0이면 손이 닿는 사각형만, 흐림이 있으면 뷰포트 전체를 복사합니다. 흐림은 복사본의 작은 밉맵을 읽는데, 그 밉맵은 버퍼 전체에서 만들어지기 때문입니다.
- 앞서 그려진 것을 휘므로 트리에서 배경보다 뒤에 두고, 여유를 주세요. 화면 맨 위에 붙은 패널은 휠 것이 위에 없습니다.
- 패널 안의 내용을 같은 모양으로 자르려면 같은 반지름의 `SoftMask` 아래에 그 내용을 두세요. 그림의 카드가 그렇게 합니다.
- 베벨, 굴절, 흐림은 모두 패널 자신의 픽셀로 셉니다. 그래서 확대된 패널이나, 더 큰 화면에 늘린 창 안의 패널도 제 크기만큼 휘고 흐려집니다.

### 직접 만든 셰이더에서의 마스크

자기 `ShaderMaterial`을 가진 노드는 그것을 그대로 씁니다. 그것도 잘리게 하려면 [`soft_mask.gdshaderinc`](addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc) 맨 위에 적힌 네 줄을 더하세요.

```glsl
#include "res://addons/zaffre_soft_mask/shaders/soft_mask.gdshaderinc"

varying vec4 zf_coords;

void vertex() {
	zf_coords = zf_mask_vertex(VERTEX, MODEL_MATRIX);
}

void fragment() {
	// ... 당신의 색 ...
	COLOR.a *= zf_mask_alpha(zf_coords);
}
```

마스크는 그 파일이 선언하는 `zf_mask_slots` 유니폼을 보고, 당신의 머티리얼의 사본에 슬롯을 올립니다. 마스크 짝마다 사본 하나입니다.

### 한계

- 마스크는 두 겹까지, 한 번에 63개까지입니다. 그보다 많으면 마스크가 꺼진 채로 있고 콘솔에 그렇게 적힙니다.
- 항목마다 따로 잘리므로, 가장자리가 반투명한 곳에서는 뒤의 항목이 비쳐 보입니다.
- 고도는 포인터 아래의 노드에게만 그 점이 자기 안인지 묻고 부모에게는 묻지 않으므로, `raycast_filter`는 마스크 자신의 노드에만 적용됩니다. 자식에게는 그 자식의 `_has_point`에서 `mask.is_point_visible(point)`를 부르거나, 그 검사를 하는 `Control`을 위에 덮으세요.
- 마스크 아래의 `SubViewport`는 잘리지 않습니다. 따로 그려지며 마스크가 그 안까지 닿지 않습니다.

## MSDF 텍스트

![외곽선과 그림자를 두른 Sharp at any size, 14에서 40 px까지 네 크기, 기호와 여러 문자의 줄, 외곽선, 그림자, 돌린 글. 오른쪽에는 고도의 Label과 MSDF 텍스트가 네 배로 키운 Rag, 어절과 아무 데서나 줄을 바꾼 한국어](docs/msdf-text.png)

1. **MsdfFont** 리소스를 만들고(**리소스 만들기 > MsdfFont**) `source`를 ttf나 otf로 가리킵니다.
2. **MsdfText** 노드를 두고 그 폰트를 줍니다.

```gdscript
var font := MsdfFont.new()
font.source = load("res://fonts/Inter-Regular.otf")
font.pixel_range = 16                         # 외곽선과 글로우는 이것의 절반까지 닿습니다

var text := MsdfText.new()
text.font = font
text.text = "Victory"
text.font_size = 96.0
text.outline_width = 6.0
text.outline_color = Color.BLACK
text.shadow_color = Color(1, 0, 0.2, 0.9)
text.shadow_offset = Vector2(0, 8)
text.shadow_blur = 4.0
text.writing_direction = MsdfText.Writing.AUTO
add_child(text)
```

- 고도가 쓰이는 글자에 대해 아틀라스를 그때그때 굽습니다. 미리 구울 것도, 텍스트가 바뀌었다고 다시 구울 것도 없습니다. 아틀라스 하나가 모든 크기를 감당합니다.
- 외곽선, 그림자, 글로우는 거리 범위의 절반까지만 닿습니다. 주어진 크기에서 그것이 몇 픽셀인지는 `font.reach(font_size)`가 알려 줍니다. 더 필요하면 `pixel_range`를 넓히세요.
- 고도는 폰트를 가져올 때 거리 범위 8텍셀, `msdf_size` 48로 설정하는데, 48 px에서 4 px까지 닿습니다. 평범한 글에는 충분하지만 외곽선에는 좁습니다. `MsdfFont`는 `msdf_size` 64에 16에서 시작합니다.

### 거리 범위

`pixel_range`는 생각해 볼 만한 유일한 설정입니다. 거리장의 폭을 텍셀로 나타낸 값이고, 서로 당기는 두 가지를 삽니다.

- **닿는 거리.** 외곽선, 그림자 번짐, 글로우는 `font.reach(font_size)` 픽셀까지만 갑니다. `font_size × pixel_range / 2 / msdf_size`입니다. 글로우는 외곽선의 바깥 가장자리에서 시작하므로 둘이 더해집니다. 그보다 멀리 가려는 효과는 폰트가 담은 만큼으로 줄어들고, 노드가 콘솔에 그렇게 알립니다.
- **가장자리의 매끄러움.** 거리장은 8비트이므로 범위 전체가 255단계에 담깁니다. 한 단계는 가장자리를 `font.edge_step(font_size)` 픽셀만큼 옮기는데, 이는 `msdf_size`가 무엇이든 `reach × 2 / 255`입니다. 가장자리는 약 1픽셀에 걸쳐 흐려지므로, 그 숫자가 가장자리가 거칠 수 있는 회색 단계의 수를 정합니다.

110px의 `O`, `msdf_size` 64에서 왼쪽 윤곽을 따라 부분적으로 밝은 단계를 센 결과:

| `pixel_range` | 닿는 거리 | 가장자리 한 단계 | 가장자리의 회색 수 |
|---|---|---|---|
| 8 | 6.9 px | 0.054 px | 92 |
| 16 (기본값) | 13.8 px | 0.108 px | 48 |
| 40 | 34.4 px | 0.27 px | 14 |

그러니 **효과가 필요한 만큼만 닿게 하고 그 이상은 두지 마세요.** 평범한 제목은 범위 8의 `MsdfFont`로, 빛나는 헤드라인은 같은 ttf를 가리키는 범위 24의 두 번째 `MsdfFont`로 두면 아틀라스 하나가 늘 뿐 모든 가장자리가 매끄럽습니다. 하나의 넓은 범위를 둘이 나눠 쓰면 평범한 제목만 공연히 계단이 집니다. `font.range_for(reach_px, font_size)`가 그만큼 닿는 가장 좁은 범위를 알려 줍니다.

아래쪽 한계는 반대편에서 옵니다. 범위는 가장자리가 흐려지는 그 1픽셀을 덮어야 하므로, `pixel_range`를 `msdf_size / 그릴 가장 작은 크기` 이상으로 두세요. `msdf_size` 64에서 범위 8은 8px까지 괜찮습니다.

`msdf_size`로는 빠져나갈 수 없습니다. 두 배로 키우면 같은 범위에서 닿는 거리가 반이 되고, 닿는 거리를 되찾으려 범위를 넓히면 가장자리 한 단계가 정확히 제자리로 돌아옵니다. 작고 복잡한 글자가 모양을 잃을 때 키우되, 매끄러운 가장자리를 위해서는 아닙니다.

### 리치 텍스트

![태그마다 그 아래에 결과: 굵은 글씨, 기울임, 밑줄, 취소선, 색과 불투명도, 한 줄 안의 세 크기, 줄을 넘는 겹친 태그, 머티리얼 하나로 그린 외곽선 줄. 오른쪽에는 글줄 안의 동전, 보석, 하트, 링크 둘, 스타일 시트에서 온 숫자](docs/rich-text.png)

| 태그 | 하는 일 |
|---|---|
| `<b>` `<i>` `<u>` `<s>` | 굵게, 기울임, 밑줄, 취소선 |
| `<color=#3ddbb4>` `<#3ddbb4>` `<color=red>` | 글자 면의 색 |
| `<alpha=#80>` | 불투명도. 다음 것이나 `</alpha>`까지 |
| `<size=48>` `<size=+8>` `<size=150%>` | 픽셀 단위 크기, 증감, 노드 크기에 대한 비율 |
| `<br>` | 줄바꿈 |
| `<noparse>` | 태그를 글자 그대로 보여 줍니다 |
| `<sprite=coin>` `<sprite=3>` `<sprite name="coin" tint=1>` | 텍스트의 스프라이트 시트에서 가져온 그림 |
| `<link=id>` | 누를 수 있는 부분 |
| `<style=Damage>` | 스타일 시트에 있는 스타일의 태그들 |

- 그 밖에 꺾쇠 안에 있는 것은 그대로 보입니다. 플레이어가 입력하는 글에는 `rich_text`를 끄세요.
- 굵게와 기울임은 구워 둔 하나의 폰트에서 만듭니다. 글자가 자라거나 기웁니다. 전용 폰트 파일이 모양은 더 좋으니, 그럴 때는 `fallbacks`나 두 번째 `MsdfFont`를 쓰세요.

### 세계의 문자

![이어지는 아랍 문자, 아랍어 안의 숫자와 괄호, 영어 줄 안의 히브리어 낱말, 기호가 붙은 태국어, 키릴 문자와 그리스 문자, 패널 안에서 줄을 바꾼 일본어](docs/world.png)

고도가 텍스트를 셰이핑하고 순서를 잡으므로, `TextServer`가 배치할 수 있는 것은 이 노드가 그립니다.

- **셰이핑.** 하프버즈가 폰트의 표를 읽습니다. 아랍 문자가 이어지고, 합자와 커닝이 적용되며, 발음 기호는 폰트가 두는 자리에 놓입니다. 언어에 따라 모양이 달라지는 문자에는 `language`(`"ar"`, `"ja"`, ...)를 설정하세요.
- **오른쪽에서 왼쪽으로.** 아랍어나 히브리어로 시작하는 문단은 오른쪽에서 시작하며, `writing_direction`으로 정할 수도 있습니다. 숫자, 괄호, 격리 문자는 유니코드 양방향 알고리즘을 따릅니다.
- **줄바꿈.** `autowrap`은 고도의 `Label`이 끊는 자리에서 끊으므로 `。`나 `」`로 줄이 시작하지 않습니다. 다른 점이 하나 있습니다. 고도는 한국어를 아무 두 음절 사이에서나 끊지만, MSDF 텍스트는 인쇄물처럼 한국어 어절을 통째로 지킵니다. 고도가 텍스트를 배치하기 전에 음절 사이에 보이지 않는 단어 결합자(U+2060)를 넣습니다. `break_anywhere`는 한국어를 포함해 글자 사이에서도 끊습니다.
- **폰트에 없는 글자**는 `fallbacks`에서 옵니다. 그쪽도 같은 방식으로 거리장으로 설정됩니다. 같은 아틀라스에 들어가면 같은 드로우 콜로 그려집니다.

### 그림, 링크, 스타일 시트

```gdscript
var sheet := MsdfSpriteSheet.new()
sheet.texture = icons
sheet.regions = {"coin": Rect2(0, 0, 32, 32), "gem": Rect2(32, 0, 32, 32)}

text.sprites = sheet
text.style_sheet = styles                     # 비워 두면 MsdfStyleSheet.default_sheet
text.text = "Deals <style=Damage>120</style> damage. Costs <sprite=coin> 400. See <link=burn>Burn</link>."

var links := MsdfLinks.new()                  # 텍스트 노드의 자식
links.clicked.connect(func(id: String) -> void: open(id))
text.add_child(links)
```

- 그림은 대문자 높이만큼 크고, 그 가운데가 대문자의 절반 높이에 놓입니다. 시트의 `scale`과 `middle`로 바꿉니다. 자기 색을 지키거나, `tint=1`이면 둘레 글자의 색을 따라갑니다.
- 시트를 가진 텍스트는 시트도 읽는 머티리얼로 그려지므로 그림이 텍스트의 배치에 함께 들어갑니다. 시트마다 머티리얼 하나입니다.
- `MsdfLinks`는 링크가 있는 곳에서만 클릭을 받으므로, 버튼 안의 텍스트는 여전히 버튼입니다. `link_at(point)`는 아무 점 아래의 링크를 찾고, `get_link_rects(id)`는 링크가 어디에 있는지 알려 줍니다.
- 스타일은 여는 태그와 닫는 태그입니다. 닫는 쪽을 비워 두면 여는 쪽에 맞는 것이 쓰입니다. 텍스트가 떠 있는 동안 스타일 시트나 스프라이트 시트를 바꿨다면 `MsdfText.refresh_all()`을 부르세요.

### 빛 효과

![aurora와 hologram이라는 낱말과 그 한국어 이름이 움직이는 빛으로 채워지고 둘레로 빛나는 모습. hologram에는 외곽선도 있습니다](docs/effects.png)

```gdscript
text.effect = MsdfText.Effect.AURORA          # 또는 MsdfText.Effect.HOLOGRAM
text.glow_width = 14.0                        # 0이면 글자 안만 채웁니다
text.glow_strength = 0.85
```

오로라는 초록, 파랑, 보라의 띠가 천천히 흐릅니다. 홀로그램은 주사선, 흔들리는 색, 가벼운 깜빡임으로 투영처럼 보입니다. 둘 다 글자색에 물을 들이므로 흰 글자에서 가장 잘 보입니다. 외곽선과 그림자도 그대로 됩니다.

- 넓은 글로우에는 넓은 거리 범위가 필요합니다. 글자 크기의 10분의 1쯤 되는 글로우에는 `pixel_range` 24 이상.
- 효과는 트리의 시계를 따르므로 트리가 멈추면 멈춥니다. 계속 움직이게 하려면 매 프레임 `MsdfText.effect_time`을 설정하세요.

### 한계

- 입력 필드, 자동 크기 조절, 말줄임이나 페이지 넘김이 없고, `<table>`, `<font>`, `<sup>`도 없습니다.
- 세로쓰기와 컬러 이모지는 없습니다. 비트맵 폰트는 그려지지만 거리장이 아니므로 외곽선이나 글로우가 붙지 않습니다.
- 굵게와 기울임은 전용 파일을 읽는 대신 하나의 폰트를 키우고 기울입니다.

## 고도 기본 노드와 비교

![272 px의 R과 k: 68 px Label을 네 배로 키우면 흐리고, 272 px로 설정한 Label, 고도 자신의 MSDF를 쓴 Label, MSDF 텍스트는 또렷합니다](docs/comparison-text.png)

**텍스트.** 확대된 `Label`은 글자를 그린 그림을 키우므로 가장자리가 흐려집니다. 그려지는 크기로 설정하면 또렷하지만, 크기마다 글리프 캐시에 비트맵이 따로 생깁니다. 고도 자신의 MSDF(폰트의 `multichannel_signed_distance_field`)는 MSDF 텍스트처럼 아틀라스 하나로 어떤 크기에서나 또렷합니다. MSDF 텍스트가 더하는 것은 이 문서의 나머지입니다. 같은 패스에서 그리는 외곽선, 그림자, 글로우, 그림과 링크가 든 리치 텍스트, 빛 효과, 그리고 소프트 마스크에 잘리는 것.

![같은 줄무늬와 글자를 네 가지로 자른 세 열. clip_contents: 모든 줄에서 각진 가장자리의 똑바른 사각형이고, 돌린 것도 그렇고, 구멍은 없습니다. clip_children: 둥근 모서리, 10 px만 부드러워진 가장자리, 돌린 모양, 테두리로 낸 구멍. SoftMask: 둥근 모서리, 30 px 흐린 가장자리, 돌린 모양, 가장자리가 부드러운 타원 구멍](docs/comparison-masks.png)

**마스크.** `clip_contents`는 노드를 돌려도 노드의 똑바른 사각형으로 자릅니다. `Panel`의 `clip_children`은 패널이 그린 것 안에 자식을 가둡니다. 둥근 모서리와 회전은 되지만, 가장 부드러운 가장자리는 `StyleBoxFlat`의 안티에일리어싱 10 px이고, 구멍은 가운데가 빈 테두리로만 낼 수 있으며 가장자리가 각집니다. `SoftMask`는 가장자리를 원하는 만큼 흐리게 하고, 타원과 그림과 구멍을 부드러운 가장자리로 자르며, 드로우 콜이 늘지 않습니다.

[`tests/measure.gd`](tests/measure.gd)로 재었습니다. 고도 4.8, 소프트웨어 GPU.

**글리프 캐시.** "The quick brown fox 0123456789"를 16에서 384 px까지 열 가지 크기로 그린 뒤의 캐시:

| | 텍스처 | 메모리 |
|---|---|---|
| `Label` | 11장: 크기마다 한두 장, 256 x 256에서 1024 x 1024 | 13.4 MB |
| 고도의 MSDF를 쓴 `Label`(코드로 읽은 `FontFile`의 설정 그대로 `msdf_size` 128, 범위 14) | 1024 x 1024 한 장 | 4.0 MB |
| MSDF 텍스트(`MsdfFont`의 기본값 `msdf_size` 64, 범위 16) | 512 x 512 한 장 | 1.0 MB |

두 거리장 아틀라스는 구운 크기가 다르며, 둘의 차이는 대부분 그 때문입니다.

**드로우 콜.** 다른 것은 화면에 없는 한 프레임:

| | Compatibility | Forward+와 Mobile |
|---|---|---|
| `Label` 40개 | 1 | 1 |
| 고도의 MSDF를 쓴 `Label` 40개 | 1 | 1 |
| MSDF 텍스트 40개 | 40 | 40 |
| 외곽선 스타일 10가지의 `Label` 40개 | 80 | 80 |
| 외곽선 스타일 10가지의, 고도의 MSDF를 쓴 `Label` 40개 | 1 | 80 |
| 외곽선 스타일 10가지의 MSDF 텍스트 40개 | 40 | 40 |
| `clip_contents`로 자른 패널 12개 | 24 | 24 |
| `clip_children`으로 자른 패널 12개 | 36 | 36 |
| `SoftMask`로 자른 패널 12개, 가장자리가 또렷하든 흐리든 | 24 | 24 |

패널마다 사각형 하나와 라벨 하나가 들어 있습니다. 고도는 따로 떨어진 `Label`들을 한 번에 묶어 그리지만 메시는 묶지 않고, MSDF 텍스트 하나하나가 메시입니다. 그래서 MSDF 텍스트 하나는 스타일이 아무리 섞여도 한 번이고, 마흔 개는 마흔 번입니다. 따로 떨어진 평범한 라벨이 많은 화면에서는 `Label`이 드로우 콜을 덜 씁니다.

재지 않은 것: 그려진 가장자리가 폰트의 윤곽에서 얼마나 떨어지는지, 텍스트를 만드는 CPU 시간, GPU 시간. 여기의 GPU는 소프트웨어 래스터라이저이므로 그 시간은 진짜 GPU에 대해 아무것도 말해 주지 않습니다.

## 시험 환경

- 리눅스의 고도 4.8-stable, 1280 x 720, 세 렌더러 전부: **Compatibility**(OpenGL 3.3), **Forward+**, **Mobile**(Vulkan 1.4).
- 셋 각각에서 `tests/run_tests.gd`의 검사 78개가 통과합니다. 실제로 그리고 픽셀을 되읽습니다. 마스크 모양, 겹침, 가장자리 번짐, 또렷한 그림 마스크와 흐린 그림 마스크, 히트 테스트, 머티리얼을 가져가고 돌려주기, 리퀴드 글래스와 확대된 패널이 자기 픽셀만큼 휘고 흐려지는지, 1배와 6배에서의 또렷함, 20배에서도 각진 모서리, 외곽선, 그림자, 리치 텍스트, 양방향 텍스트, 줄바꿈, 통째로 지켜지는 한국어 어절, 어느 줄에서나 대문자 높이에 놓이는 줄 안의 그림, 링크, 스타일 시트, 아틀라스마다 메시 하나, 마스크에 잘리는 텍스트, 주어진 거리 범위에서 가장자리가 지키는 회색의 수, 그리고 가장자리가 어느 각도에서나 같은 폭으로 흐려지는지.
- 데모 여덟 쪽도 셋에서 같게 나오는데, 예외가 둘 있습니다. 그 밖에는 어떤 채널에서도 255 중 7을 넘게 다른 픽셀이 없고, 마스크 가장자리의 낱 픽셀 7개만 예외입니다(많아야 42). 빛 효과는 시계를 따르므로 한 렌더러에서 두 번만 돌려도 달라집니다. 흐린 유리는 Forward+에서 255 중 많아야 87까지 다른데, 흐린 패널 안에서만 그렇고 다른 곳은 같습니다. 흐림은 화면 복사본의 작은 밉맵을 읽고, Forward+는 그 밉맵을 자기 방식으로 만듭니다. Mobile은 그곳에서도 Compatibility와 3 이내로 같습니다.
- GPU는 내내 소프트웨어였습니다. OpenGL은 Mesa llvmpipe, 불칸은 lavapipe, Xvfb 아래. 진짜 드라이버로는 시험하지 않았고, 소프트웨어 래스터라이저는 정밀도에도, 드라이버 고유의 한계에도 너그럽습니다.
- 휴대폰, 웹 내보내기, XR은 시험하지 않았습니다.
- 드로우 콜과 글리프 캐시 메모리는 [위](#고도-기본-노드와-비교)에서 고도의 기본 노드와 비교해 재었고, 가장자리 정확도와 속도는 재지 않았습니다.

## 개발

이 저장소는 두 애드온이 들어 있는 고도 프로젝트입니다. 고도로 열어서 작업하세요. 실행하면 데모가 뜹니다. 숫자 키 1에서 8, 또는 오른쪽 위의 버튼으로 쪽을 넘깁니다.

```bash
godot --path . --headless --import
godot --path . --resolution 1280x720 --quit-after 400 res://tests/run_tests.tscn
godot --path . --resolution 1280x720 --quit-after 400 res://tests/run_tests.tscn -- --shots
godot --path . --resolution 3200x1800 --quit-after 600 res://demo/shots.tscn -- -o docs -w 1600
godot --path . --resolution 1280x720 --quit-after 600 res://tests/measure.tscn
godot --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 --quit-after 900 res://tests/run_tests.tscn
```

프로젝트는 Compatibility로 설정되어 있으므로, 다른 렌더러는 마지막 줄처럼 시험합니다(세 번째는 `mobile`). 시험과 그림은 실제로 그리고 픽셀을 되읽으므로 디스플레이가 필요합니다. `--headless`로는 안 됩니다. 디스플레이가 없는 기계에서는 `xvfb-run -a`로 됩니다. 검사가 하나라도 실패하면 테스트는 1로 끝나고, `--shots`를 주면 시험마다 그림 하나를 `user://test-shots`에 씁니다. `demo/shots.tscn`은 위의 그림들을 쓰고, `tests/measure.tscn`은 비교에 나온 수치를 출력합니다. 쓰는 너비의 두 배로 띄워 그린 뒤 그 너비로 줄이므로, 쓰이는 픽셀마다 그려진 표본이 넷씩 들어갑니다. 여기 있는 것은 모두 도형 아니면 거리장이라, 크게 그리면 정말로 더 많은 것이 그려집니다. 데모는 모든 페이지를 코드로 만들고 그림도 직접 그리므로, 그림 파일이 필요 없습니다.

## 라이선스

[MIT](LICENSE).

- 데모 폰트는 SIL 오픈 폰트 라이선스를 따르며 애드온의 일부가 아닙니다. 하다 타입 파운드리의 LevelUp([라이선스](demo/fonts/LevelUp-LICENSE.txt)), The Inter Project Authors의 Inter([라이선스](demo/fonts/Inter-LICENSE.txt)), The Noto Project Authors의 Noto Sans Arabic과 Noto Sans Thai([아랍](demo/fonts/NotoSansArabic-LICENSE.txt), [태국](demo/fonts/NotoSansThai-LICENSE.txt)).
- 거리장은 고도 자신의 MSDF 기능에서 옵니다. 그 기능은 빅토르 흘룸스키의 [msdfgen](https://github.com/chlumsky/msdfgen)을 씁니다. 여기에 복사된 것은 없습니다.
