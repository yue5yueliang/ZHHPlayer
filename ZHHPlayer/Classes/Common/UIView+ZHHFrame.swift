//
//  UIView+ZHHFrame.swift
//  ZHHPlayer
//
//  Created by 桃色三岁 on 11/30/2026.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//
//  UIView frame / center 便捷读写扩展，方便控制层手写布局。
//
import UIKit

// MARK: - 布局便捷属性

/// 视图 frame / center 便捷读写扩展。
///
/// 职责：为控制层手写布局提供 x / y / width / height / 边距 / 中心点等简写属性，
/// `zhh_width` / `zhh_height` 读取的是 bounds，其余与 frame / center 语义一致。
public extension UIView {
    // 位置：左上角坐标

    /// frame.origin.x
    var zhh_x: CGFloat {
        get { frame.origin.x }
        set { frame.origin.x = newValue }
    }

    /// frame.origin.y
    var zhh_y: CGFloat {
        get { frame.origin.y }
        set { frame.origin.y = newValue }
    }

    // 尺寸：读取 bounds，写入 frame

    /// 宽度：读取 bounds.width，写入 frame.size.width
    var zhh_width: CGFloat {
        get { bounds.width }
        set { frame.size.width = newValue }
    }

    /// 高度：读取 bounds.height，写入 frame.size.height
    var zhh_height: CGFloat {
        get { bounds.height }
        set { frame.size.height = newValue }
    }

    // 四边：top / bottom / left / right

    /// 上边距，等价于 frame.origin.y
    var zhh_top: CGFloat {
        get { frame.origin.y }
        set { frame.origin.y = newValue }
    }

    /// 下边界（frame.maxY），写入时保持高度不变并移动 y
    var zhh_bottom: CGFloat {
        get { frame.origin.y + frame.size.height }
        set { frame.origin.y = newValue - frame.size.height }
    }

    /// 左边距，等价于 frame.origin.x
    var zhh_left: CGFloat {
        get { frame.origin.x }
        set { frame.origin.x = newValue }
    }

    /// 右边界（frame.maxX），写入时保持宽度不变并移动 x
    var zhh_right: CGFloat {
        get { frame.origin.x + frame.size.width }
        set { frame.origin.x = newValue - frame.size.width }
    }

    // 中心点

    /// center.x
    var zhh_centerX: CGFloat {
        get { center.x }
        set { center.x = newValue }
    }

    /// center.y
    var zhh_centerY: CGFloat {
        get { center.y }
        set { center.y = newValue }
    }

    // 整体 origin / size

    /// frame.origin
    var zhh_origin: CGPoint {
        get { frame.origin }
        set { frame.origin = newValue }
    }

    /// frame.size
    var zhh_size: CGSize {
        get { frame.size }
        set { frame.size = newValue }
    }
}
