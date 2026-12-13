# Sepiabox

## 개요·기술 스택
- 사진 앱에서 공유받은 사진을 앨범으로 모아 두는 추억 사진첩. 앨범은 파일(.sepiabox)로 다른 사람에게 공유.
- SwiftUI, iOS 17+ (iPhone 전용), Observation, 서버 없음.
- 저장: App Group `group.com.addvalue.sepiabox`의 `Albums/<id>/album.json` + 사진 파일.
- Xcode 16+ 폴더 동기화 그룹. 새 파일은 폴더에 만들면 됨.

## 폴더 구조
```
Sepiabox/       앱: 목록·앨범 화면, AlbumArchive(파일 공유)
SepiaboxShare/  공유 확장
Shared/         두 타깃 공용: AlbumStore, Thumbnail, Localizable.xcstrings
```

## 규칙
- 오프라인 전용. 외부 API·광고·분석 SDK 없음.
- 공유하는 사진에서는 위치 정보를 지운다.
- 번들 ID: com.addvalue.sepiabox, 확장 com.addvalue.sepiabox.share. 팀 A7QB8PT33N.
- App ID `Sepiabox`, `Sepiabox Share`와 App Group은 등록됨.

- 처리방침·지원 URL: https://outinletter.github.io/privacy-policy/sepiabox.html
- 저장소: https://github.com/outinletter/sepiabox (공개)

## 명령어
- `xcodebuild -project Sepiabox.xcodeproj -scheme Sepiabox -destination 'generic/platform=iOS' -quiet CODE_SIGNING_ALLOWED=NO build`

## App Store
- ASC 앱 6842983021 (기본 언어 한국어), 카테고리 사진 및 비디오, 저작권 "2026 BS Jeon", 앱 프라이버시: 수집 없음

## 빌드 넘버 / 배포 규칙

- TestFlight 업로드 또는 App Store 심사 신청 시를 제외하고는 빌드 넘버(CFBundleVersion / CURRENT_PROJECT_VERSION)를 올리지 않는다.
- 일반 작업 후에는 빌드 넘버를 그대로 둔 채 GitHub에 푸시하고 아이폰에 설치한다.
