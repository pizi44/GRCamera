import UIKit

struct GRFrameMetadata {
    var style: GRFrameStyle = .classicWhite
    var model: String = "RICOH GR III"
    var focal: String = "24mm"
    var aperture: String = "f/1.8"
    var shutter: String = "1/250s"
    var iso: String = "400"
    var recipeName: String = "Positive Film"
    var note: String = ""
    var showDateStamp: Bool = false
    var date: Date = Date()
}

enum GRFrameRenderer {
    static func render(image: UIImage, meta: GRFrameMetadata) -> UIImage {
        let imgSize = image.size
        // CRITICAL for 48MP (8064x6048): force scale = 1.0 so UIGraphicsImageRenderer never multiplies by @3x!
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true

        guard meta.style != .none else {
            if !meta.showDateStamp { return image }
            let renderer = UIGraphicsImageRenderer(size: imgSize, format: fmt)
            return renderer.image { ctx in
                image.draw(at: .zero)
                drawDateStamp(in: ctx.cgContext, rect: CGRect(origin: .zero, size: imgSize), date: meta.date)
            }
        }

        let base = max(imgSize.width, imgSize.height)
        let padSide = round(base * (meta.style == .filmBorder ? 0.045 : 0.052))
        let padTop = meta.style == .galleryBottom ? 0 : padSide
        let footerH = round(base * (meta.style == .galleryBottom ? 0.115 : 0.13))
        let outSize = CGSize(
            width: imgSize.width + (meta.style == .galleryBottom ? 0 : padSide * 2),
            height: imgSize.height + padTop + footerH
        )

        let isDark = (meta.style == .darkroomBlack || meta.style == .filmBorder)
        let bgColor = isDark
            ? (meta.style == .filmBorder ? UIColor(red: 0.043, green: 0.043, blue: 0.047, alpha: 1) : UIColor(red: 0.067, green: 0.067, blue: 0.075, alpha: 1))
            : UIColor(red: 0.965, green: 0.961, blue: 0.949, alpha: 1)

        let renderer = UIGraphicsImageRenderer(size: outSize, format: fmt)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            bgColor.setFill()
            cg.fill(CGRect(origin: .zero, size: outSize))

            let imgOrigin = CGPoint(x: meta.style == .galleryBottom ? 0 : padSide, y: padTop)
            let imgRect = CGRect(origin: imgOrigin, size: imgSize)
            image.draw(in: imgRect)

            if meta.showDateStamp || meta.style == .filmBorder {
                drawDateStamp(in: cg, rect: imgRect, date: meta.date)
            }

            let primary = isDark ? UIColor(white: 0.94, alpha: 1) : UIColor(white: 0.08, alpha: 1)
            let secondary = isDark ? UIColor(white: 0.94, alpha: 0.58) : UIColor(white: 0.08, alpha: 0.56)
            let crimson = UIColor(red: 0.839, green: 0.231, blue: 0.184, alpha: 1)

            let leftX = meta.style == .galleryBottom ? round(outSize.width * 0.045) : padSide
            let rightX = meta.style == .galleryBottom ? outSize.width - round(outSize.width * 0.045) : outSize.width - padSide
            let centerY = imgRect.maxY + footerH * 0.52

            let titleSize = max(16, round(footerH * 0.24))
            let subSize = max(11, round(footerH * 0.14))

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: titleSize, weight: .bold),
                .foregroundColor: primary
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: subSize, weight: .medium),
                .foregroundColor: secondary
            ]
            let exifAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: subSize * 1.12, weight: .semibold),
                .foregroundColor: primary
            ]

            let modelStr = meta.model.uppercased() as NSString
            let modelSize = modelStr.size(withAttributes: titleAttrs)
            modelStr.draw(at: CGPoint(x: leftX, y: centerY - modelSize.height * 0.82), withAttributes: titleAttrs)

            // GR crimson accent dot
            let dotRadius = max(3, titleSize * 0.13)
            let dotCenter = CGPoint(x: leftX + modelSize.width + dotRadius * 2.8, y: centerY - modelSize.height * 0.32)
            crimson.setFill()
            cg.fillEllipse(in: CGRect(x: dotCenter.x - dotRadius, y: dotCenter.y - dotRadius, width: dotRadius * 2, height: dotRadius * 2))

            let recipeLabel = meta.note.isEmpty ? meta.recipeName.uppercased() : "\(meta.recipeName.uppercased()) · \(meta.note)"
            (recipeLabel as NSString).draw(at: CGPoint(x: leftX, y: centerY + subSize * 0.25), withAttributes: subAttrs)

            let exifText = "\(meta.focal)  \(meta.aperture)  \(meta.shutter)  ISO \(meta.iso)" as NSString
            let exifSize = exifText.size(withAttributes: exifAttrs)
            exifText.draw(at: CGPoint(x: rightX - exifSize.width, y: centerY - exifSize.height * 0.95), withAttributes: exifAttrs)

            let fmtDate = DateFormatter()
            fmtDate.dateFormat = "yyyy.MM.dd"
            let dateStr = fmtDate.string(from: meta.date) as NSString
            let dateSize = dateStr.size(withAttributes: subAttrs)
            dateStr.draw(at: CGPoint(x: rightX - dateSize.width, y: centerY + subSize * 0.25), withAttributes: subAttrs)
        }
    }

    private static func drawDateStamp(in cg: CGContext, rect: CGRect, date: Date) {
        let fmt = DateFormatter()
        fmt.dateFormat = "''yy MM dd"
        let str = fmt.string(from: date) as NSString
        let size = max(18, round(min(rect.width, rect.height) * 0.036))
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: size, weight: .bold),
            .foregroundColor: UIColor(red: 1.0, green: 0.62, blue: 0.23, alpha: 0.95)
        ]
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: size * 0.4, color: UIColor(red: 1, green: 0.42, blue: 0.08, alpha: 0.85).cgColor)
        let ts = str.size(withAttributes: attrs)
        str.draw(at: CGPoint(x: rect.maxX - ts.width - size * 1.1, y: rect.maxY - ts.height - size * 0.85), withAttributes: attrs)
        cg.restoreGState()
    }
}
