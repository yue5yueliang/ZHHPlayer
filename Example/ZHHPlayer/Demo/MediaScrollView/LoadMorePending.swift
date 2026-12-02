//
//  LoadMorePending.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

/// loadMore 回弹状态：记录「数据变长前」的 total，供追加数据后判断是否需要延迟复位。
///
/// 三态语义（相对当前 totalCount）：
/// - 无 pending：recorded == 0
/// - 已锚定：recorded == currentCount（停在末项 / 短列表时记下当前档位，等待 loadMore）
/// - 已变长：recorded < currentCount（数据已追加，需延迟复位到 recorded - 1）
///
/// 把原先散落在各处的 `pending > 0 && pending < totalCount` 裸判断收敛为语义方法。
struct LoadMorePending {
    /// 记录的总数；0 表示无 pending
    private(set) var recordedCount: Int = 0

    /// 是否存在 pending（对应原 `pending > 0`）
    var hasPending: Bool { recordedCount > 0 }

    /// 数据是否已变长（对应原 `pending > 0 && pending < totalCount`）
    func hasGrown(currentCount: Int) -> Bool {
        recordedCount > 0 && recordedCount < currentCount
    }

    /// 变长前末项的前一行索引，作为延迟复位的对齐目标（对应原 `pending - 1`）
    var alignmentIndex: Int { max(0, recordedCount - 1) }

    /// 锚定当前总数（覆盖，对应原 `pending = totalCount`）
    mutating func record(_ count: Int) { recordedCount = count }

    /// 仅当无 pending 时锚定（对应原 `if pending == 0 { pending = totalCount }`）
    mutating func recordIfEmpty(_ count: Int) {
        if recordedCount == 0 { recordedCount = count }
    }

    /// 清空（对应原 `pending = 0`）
    mutating func clear() { recordedCount = 0 }
}
