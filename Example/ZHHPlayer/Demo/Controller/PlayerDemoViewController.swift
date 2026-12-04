//
//  PlayerDemoViewController.swift
//  ZHHPlayer_Example
//
//  Created by 桃色三岁 on 2026/11/30.
//  Copyright (c) 2026 桃色三岁. All rights reserved.
//

import UIKit

/// Demo 首页：三层精选入口，标题说明「测什么」
final class PlayerDemoViewController: UIViewController {

    /// ViewModel
    private let viewModel: PlayerDemoViewModel

    /// 场景列表
    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.dataSource = self
        tableView.delegate = self
        tableView.estimatedRowHeight = 64
        tableView.rowHeight = UITableView.automaticDimension
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
        return tableView
    }()

    private static let cellReuseIdentifier = "PlayerDemoCell"

    /// 依赖注入
    init(viewModel: PlayerDemoViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "ZHHPlayer"
        view.backgroundColor = .systemBackground
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        viewModel.loadData()
        tableView.reloadData()
    }

    override var shouldAutorotate: Bool { false }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
}

// MARK: - UITableViewDataSource / Delegate

extension PlayerDemoViewController: UITableViewDataSource, UITableViewDelegate {

    func numberOfSections(in tableView: UITableView) -> Int {
        viewModel.numberOfSections
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        viewModel.numberOfItems(in: section)
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        viewModel.sectionTitle(at: section)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: Self.cellReuseIdentifier, for: indexPath)
        var config = cell.defaultContentConfiguration()
        if let item = viewModel.item(at: indexPath) {
            config.text = item.title
            config.secondaryText = item.subtitle
            config.textProperties.font = .systemFont(ofSize: 16, weight: .semibold)
            config.secondaryTextProperties.font = .systemFont(ofSize: 13)
            config.secondaryTextProperties.color = .secondaryLabel
            config.secondaryTextProperties.numberOfLines = 2
        }
        cell.contentConfiguration = config
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let item = viewModel.item(at: indexPath) else { return }
        let destination = viewModel.makeViewController(for: item.kind)
        destination.title = item.title
        destination.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(destination, animated: true)
    }
}
