import Foundation

/// 펫 몸 모양. 감자(기본)와 고구마.
public enum PetShape: String, CaseIterable {
    case potato
    case goguma

    /// 펫 창 높이(pt). 고구마는 쉬는 자세 맨 위가 약 64, 점프가 +15 라 창을 80 으로 키운다.
    public var windowHeight: CGFloat {
        switch self {
        case .potato: return 64
        case .goguma: return 80
        }
    }
}

/// "펫 모양" 설정(UserDefaults)을 읽고 바꿀 때 쓰는 규칙.
public enum PetShapeChoice {
    public static let defaultsKey = "claudepet_pet_shape"

    /// 저장값 해석. 값이 없거나 모르는 값이면 감자(지금까지와 같은 모습).
    public static func resolve(_ raw: Any?) -> PetShape {
        guard let s = raw as? String, let shape = PetShape(rawValue: s) else { return .potato }
        return shape
    }

    /// 모양을 바꿀 때 펫이 쓰던 색 번호를 새 팔레트에서도 쓸 수 있으면 그대로, 넘치면 0(메인 펫 색).
    public static func carriedColorIndex(_ index: Int, paletteCount: Int) -> Int {
        (index >= 0 && index < paletteCount) ? index : 0
    }
}
