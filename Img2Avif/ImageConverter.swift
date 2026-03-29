import SwiftUI
import ImageIO
import UniformTypeIdentifiers

class ImageConverter: ObservableObject {
    // 输入输出路径
    @Published var inputPath: String = ""
    @Published var outputPath: String = ""
    
    // 选项
    @Published var quality: Double = 80
    @Published var keepStructure: Bool = true
    @Published var deleteOriginal: Bool = false
    
    // 状态
    @Published var isConverting: Bool = false
    @Published var progress: Double = 0
    @Published var statusMessage: String = "就绪"
    @Published var totalFiles: Int = 0
    @Published var processedFiles: Int = 0
    @Published var logMessages: [String] = []
    
    // 支持的图片格式
    private let supportedExtensions = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "tif", "ico"]
    
    // 转换任务
    private var conversionTask: Task<Void, Never>?
    
    // MARK: - 文件夹选择
    
    func selectInputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择包含图片的文件夹"
        
        if panel.runModal() == .OK, let url = panel.url {
            inputPath = url.path
            if outputPath.isEmpty {
                outputPath = url.appendingPathComponent("avif_output").path
            }
        }
    }
    
    func selectOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择输出文件夹"
        
        if panel.runModal() == .OK, let url = panel.url {
            outputPath = url.path
        }
    }
    
    func openOutputFolder() {
        let url = URL(fileURLWithPath: outputPath)
        NSWorkspace.shared.open(url)
    }
    
    // MARK: - 转换逻辑
    
    func startConversion() {
        if isConverting {
            cancelConversion()
            return
        }
        
        guard !inputPath.isEmpty, !outputPath.isEmpty else { return }
        guard inputPath != outputPath else {
            log("✗ 输入和输出路径不能相同")
            return
        }
        
        // 确认删除操作
        if deleteOriginal {
            let alert = NSAlert()
            alert.messageText = "确认删除原文件"
            alert.informativeText = "转换后删除原文件操作不可恢复！确定继续吗？"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "确定")
            alert.addButton(withTitle: "取消")
            
            if alert.runModal() != .alertFirstButtonReturn {
                return
            }
        }
        
        isConverting = true
        logMessages = []
        processedFiles = 0
        progress = 0
        
        conversionTask = Task { [weak self] in
            guard let self = self else { return }
            
            await MainActor.run {
                self.statusMessage = "正在扫描图片..."
            }
            
            // 获取所有图片文件
            let imageFiles = self.getImageFiles(from: self.inputPath)
            let total = imageFiles.count
            
            await MainActor.run {
                self.totalFiles = total
                self.log("找到 \(total) 个图片文件")
            }
            
            if total == 0 {
                await MainActor.run {
                    self.statusMessage = "未找到图片文件"
                    self.isConverting = false
                }
                return
            }
            
            var successCount = 0
            var failCount = 0
            let inputBase = URL(fileURLWithPath: self.inputPath)
            let outputBase = URL(fileURLWithPath: self.outputPath)
            
            for (index, fileURL) in imageFiles.enumerated() {
                if Task.isCancelled { break }
                
                let outputFile: URL
                
                if self.keepStructure {
                    let relativePath = fileURL.deletingLastPathComponent().path
                        .replacingOccurrences(of: inputBase.path, with: "")
                        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if relativePath.isEmpty {
                        outputFile = outputBase.appendingPathComponent(fileURL.deletingPathExtension().lastPathComponent).appendingPathExtension("avif")
                    } else {
                        outputFile = outputBase
                            .appendingPathComponent(relativePath)
                            .appendingPathComponent(fileURL.deletingPathExtension().lastPathComponent)
                            .appendingPathExtension("avif")
                    }
                } else {
                    outputFile = outputBase.appendingPathComponent(fileURL.deletingPathExtension().lastPathComponent).appendingPathExtension("avif")
                }
                
                let result = self.convertImage(at: fileURL, to: outputFile)
                
                await MainActor.run {
                    self.processedFiles = index + 1
                    self.progress = Double(index + 1) / Double(total)
                    self.statusMessage = "正在转换: \(fileURL.lastPathComponent)"
                }
                
                if result.success {
                    successCount += 1
                    await MainActor.run {
                        self.log("✓ \(fileURL.lastPathComponent) → \(outputFile.lastPathComponent)")
                    }
                    
                    if self.deleteOriginal {
                        try? FileManager.default.removeItem(at: fileURL)
                        await MainActor.run {
                            self.log("  已删除原文件: \(fileURL.lastPathComponent)")
                        }
                    }
                } else {
                    failCount += 1
                    await MainActor.run {
                        self.log("✗ \(fileURL.lastPathComponent): \(result.error ?? "未知错误")")
                    }
                }
            }
            
            await MainActor.run {
                self.statusMessage = "完成 - 成功: \(successCount), 失败: \(failCount)"
                self.isConverting = false
                self.log("\n转换完成！成功: \(successCount), 失败: \(failCount)")
            }
        }
    }
    
    func cancelConversion() {
        conversionTask?.cancel()
        isConverting = false
        statusMessage = "已取消"
        log("转换已取消")
    }
    
    // MARK: - 私有方法
    
    private func getImageFiles(from folder: String) -> [URL] {
        let folderURL = URL(fileURLWithPath: folder)
        var imageFiles: [URL] = []
        
        guard let enumerator = FileManager.default.enumerator(
            at: folderURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return imageFiles
        }
        
        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            if supportedExtensions.contains(ext) {
                imageFiles.append(fileURL)
            }
        }
        
        return imageFiles
    }
    
    private func convertImage(at inputURL: URL, to outputURL: URL) -> (success: Bool, error: String?) {
        do {
            // 创建输出目录
            let outputDir = outputURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
            
            // 读取源图片
            guard let source = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return (false, "无法读取图片")
            }
            
            // 设置 AVIF 编码选项
            let qualityValue = quality / 100.0
            let options: [CFString: Any] = [
                kCGImageDestinationLossyCompressionQuality: qualityValue
            ]
            
            // 创建目标图片
            guard let destination = CGImageDestinationCreateWithURL(
                outputURL as CFURL,
                AVIFUTI as CFString,
                1,
                nil
            ) else {
                return (false, "无法创建目标文件")
            }
            
            CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
            
            if CGImageDestinationFinalize(destination) {
                return (true, nil)
            } else {
                return (false, "写入文件失败")
            }
        } catch {
            return (false, error.localizedDescription)
        }
    }
    
    private func log(_ message: String) {
        DispatchQueue.main.async {
            self.logMessages.append(message)
        }
    }
}

// AVIF 的 UTI (Uniform Type Identifier)
private let AVIFUTI: String = "public.avif"
