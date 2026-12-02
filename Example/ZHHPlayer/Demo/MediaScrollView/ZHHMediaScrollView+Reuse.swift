//
//  ZHHMediaScrollView+Reuse.swift
//  ZHHMediaScrollView
//
//  Created by 桃色三岁 on 2022/5/11.
//  Copyright (c) 2022 桃色三岁. All rights reserved.
//

import UIKit

// MARK: - 注册与复用

extension ZHHMediaScrollView {

    /// 清除指定标识的注册与复用池
    func clearRegistration(for identifier: String) {
        cellNibs.removeValue(forKey: identifier)
        cellClasses.removeValue(forKey: identifier)
        reusableCells.removeValue(forKey: identifier)
    }

    /// 解析 identifier 对应的 Cell 类型（Class 优先，否则从 Nib 推导）
    func cellClassFor(identifier: String) -> ZHHMediaScrollViewCell.Type {
        if let cls = cellClasses[identifier] {
            return cls
        }

        if let nib = cellNibs[identifier] {
            let cell = createCell(from: nib, identifier: identifier)
            let cls = type(of: cell)
            cellClasses[identifier] = cls
            saveToReusablePool(cell)
            return cls
        }

        preconditionFailure("未注册标识符 \(identifier) - 请先调用 register 方法")
    }

    /// 从 Nib 实例化 Cell，并校验复用标识
    func createCell(from nib: UINib, identifier: String) -> ZHHMediaScrollViewCell {
        let views = nib.instantiate(withOwner: self, options: nil)
        guard views.count == 1, let cell = views.first as? ZHHMediaScrollViewCell else {
            preconditionFailure("Nib 必须只包含一个 ZHHMediaScrollViewCell 实例，identifier=\(identifier)")
        }

        let existingId = cell.reuseIdentifier
        if !existingId.isEmpty, existingId != identifier {
            preconditionFailure("Nib 中的复用标识符 (\(existingId)) 与注册标识符 (\(identifier)) 不一致")
        }

        if cell.reuseIdentifier.isEmpty {
            cell.setReuseIdentifier(identifier)
        }

        return cell
    }

    /// 从复用池取出 Cell；池空则新建
    func dequeueReusableCell(withIdentifier identifier: String) -> ZHHMediaScrollViewCell {
        if var pool = reusableCells[identifier], !pool.isEmpty {
            let cell = pool.removeLast()
            reusableCells[identifier] = pool
            UIView.performWithoutAnimation {
                cell.prepareForReuse()
            }
            return cell
        }

        // 创建新实例
        if let nib = cellNibs[identifier] {
            return createCell(from: nib, identifier: identifier)
        }

        if let cls = cellClasses[identifier] {
            return cls.init(reuseIdentifier: identifier)
        }

        preconditionFailure("未注册标识符 \(identifier)")
    }

    /// 将 Cell 放回复用池并移出视图树
    func saveToReusablePool(_ cell: ZHHMediaScrollViewCell?) {
        guard let cell = cell else { return }
        let identifier = cell.reuseIdentifier

        var pool = reusableCells[identifier] ?? []
        if !pool.contains(where: { $0 === cell }) { pool.append(cell) }
        reusableCells[identifier] = pool
        cell.removeFromSuperview()
    }
}
