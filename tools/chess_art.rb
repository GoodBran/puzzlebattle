# Cburnett's diagrams from Wikimedia Commons. See mygame/sprites/pieces/CREDITS.txt.
require 'open3'
require_relative '../mygame/app/ui/board_view'

module ChessArt
  PIECES = %w[p r n b q k]
  INK = '#151220'
  IVORY = '#fffcf0'
  SLATE = '#211e2d'
  SILVER = '#eae5ee'

  def self.bake_pieces(preview)
    FileUtils.mkdir_p("#{ROOT}/pieces")
    samples = []
    { 'w' => 'l', 'b' => 'd' }.each do |side, tone|
      PIECES.each do |role|
        svg = File.binread(File.join(__dir__, "pieces/Chess_#{role}#{tone}t45.svg"))
        path = "#{ROOT}/pieces/#{side}#{role}.png"
        render(pixel_art(svg, side), path, BoardView::SQ)
        samples << File.binread(path) if preview
      end
    end
    preview_boards(samples, preview) if preview
  end

  # Keep the original paths. Snap them to the playing grid and tint just
  # the edges with a copy shifted two pixels in the 45-unit source drawing.
  def self.pixel_art(svg, side)
    white = side == 'w'
    drawing = svg.gsub(/#000(?:000)?\b/, INK).gsub(/#fff(?:fff)?\b/, white ? IVORY : SILVER)
    drawing.gsub!(/fill:\s*#{INK}/, "fill:#{SLATE}") unless white
    shift = (white ? -2 : 2) * 45.0 / BoardView::SQ
    filter = <<~SVG
      <defs>
        <filter id="rim" color-interpolation-filters="sRGB">
          <feOffset dx="#{shift}" dy="#{shift}" result="shifted"/>
          <feFlood flood-color="#{white ? INK : SILVER}"/>
          <feComposite in="shifted" operator="over"/>
          <feComposite in2="SourceGraphic" operator="arithmetic" k2="0.16" k3="0.84"/>
          <feBlend in2="SourceGraphic" mode="#{white ? 'darken' : 'lighten'}"/>
          <feComposite in2="SourceAlpha" operator="in"/>
        </filter>
      </defs>
      <g shape-rendering="crispEdges" filter="url(#rim)">
    SVG
    drawing.sub(/<svg [^>]+>/) { |root| root + filter }.sub('</svg>', '</g></svg>')
  end

  def self.render(svg, output, width)
    _, error, status = Open3.capture3('rsvg-convert', '--width', width.to_s, '--output', output,
                                     stdin_data: svg)
    raise "Cannot render #{output}: #{error}" unless status.success?
  rescue Errno::ENOENT
    abort 'Install librsvg (brew install librsvg on macOS) to rebuild the chess pieces.'
  end

  def self.preview_boards(samples, path)
    palettes = BoardView::THEMES.values
    tile = 96
    width = samples.size * tile
    svg = %(<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="#{width}" height="#{palettes.size * tile}">)
    palettes.each_with_index do |colors, row|
      samples.each_with_index do |sample, col|
        box = %(x="#{col * tile}" y="#{row * tile}" width="#{tile}" height="#{tile}")
        svg << %(<rect #{box} fill="#{colors[(row + col) % 2]}"/>)
        svg << %(<image #{box} xlink:href="data:image/png;base64,#{[sample].pack('m0')}"/>)
      end
    end
    render(svg << '</svg>', path, width)
  end
end
