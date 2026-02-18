# The MIT License (MIT)

# Copyright (c) 2024 Mike DeAngelo Google, Inc.

# Permission is hereby granted, free of charge, to any person obtaining a copy of
# this software and associated documentation files (the "Software"), to deal in
# the Software without restriction, including without limitation the rights to
# use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
# the Software, and to permit persons to whom the Software is furnished to do so,
# subject to the following conditions:

# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.

# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

# frozen_string_literal: true

require 'gzr/modules/filehelper'
require 'tmpdir'
require 'pathname'
require 'stringio'
require 'rubygems/package'
require 'zip'

RSpec.describe Gzr::FileHelper do
  let(:helper) do
    obj = Object.new
    obj.extend(Gzr::FileHelper)
    obj
  end

  # ── read_file ──────────────────────────────────────────────────────────────

  describe '#read_file' do
    it 'reads a JSON file from a path and returns a symbolized-key hash' do
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'data.json')
        File.write(path, '{"key":"value","num":42}')
        result = helper.read_file(path)
        expect(result).to eq(key: 'value', num: 42)
      end
    end

    it 'reads JSON from a StringIO without touching the filesystem' do
      sio = StringIO.new('{"a":1,"b":true}')
      expect(helper.read_file(sio)).to eq(a: 1, b: true)
    end

    it 'returns an empty hash when the JSON document is null/nil' do
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'null.json')
        File.write(path, 'null')
        expect(helper.read_file(path)).to eq({})
      end
    end

    it 'yields the parsed hash to a block' do
      sio = StringIO.new('{"x":"y"}')
      yielded = nil
      helper.read_file(sio) { |data| yielded = data }
      expect(yielded).to eq(x: 'y')
    end

    it 'returns the parsed hash directly when no block is given' do
      sio = StringIO.new('{"z":99}')
      expect(helper.read_file(sio)).to eq(z: 99)
    end
  end

  # ── write_file – plain output ──────────────────────────────────────────────

  describe '#write_file (plain output)' do
    it 'writes to the provided output IO when base_dir is nil' do
      output = StringIO.new
      helper.write_file('irrelevant.json', nil, nil, output) { |f| f.write('hello') }
      expect(output.string).to eq('hello')
    end

    it 'returns the output IO without a block so callers can write later' do
      output = StringIO.new
      result = helper.write_file('irrelevant.json', nil, nil, output)
      expect(result).to be(output)
    end
  end

  # ── write_file – disk ──────────────────────────────────────────────────────

  describe '#write_file (disk)' do
    it 'creates a file in the base_dir' do
      Dir.mktmpdir do |dir|
        helper.write_file('out.json', dir) { |f| f.write('disk content') }
        expect(File.read(File.join(dir, 'out.json'))).to eq('disk content')
      end
    end

    it 'creates intermediate subdirectories and writes the file' do
      Dir.mktmpdir do |dir|
        helper.write_file('out.json', dir, Pathname.new('sub/dir')) do |f|
          f.write('nested')
        end
        expect(File.read(File.join(dir, 'sub', 'dir', 'out.json'))).to eq('nested')
      end
    end

    it 'replaces forward slashes in the filename with the unicode division slash' do
      Dir.mktmpdir do |dir|
        helper.write_file('my/file.json', dir) { |f| f.write('safe name') }
        # The slash in the name should be replaced, not treated as a path separator
        safe_name = "my\u{2215}file.json"
        expect(File.read(File.join(dir, safe_name))).to eq('safe name')
      end
    end
  end

  # ── write_file – zip archive ───────────────────────────────────────────────

  describe '#write_file (zip archive)' do
    it 'adds a file entry to a Zip::File archive' do
      Dir.mktmpdir do |dir|
        zip_path = File.join(dir, 'output.zip')

        Zip::File.open(zip_path, Zip::File::CREATE) do |zip|
          helper.write_file('data.json', zip) { |f| f.write('{"zip":true}') }
        end

        Zip::File.open(zip_path) do |zip|
          expect(zip.read('data.json')).to eq('{"zip":true}')
        end
      end
    end

    it 'adds a file to a subdirectory entry inside a zip archive' do
      Dir.mktmpdir do |dir|
        zip_path = File.join(dir, 'output.zip')

        Zip::File.open(zip_path, Zip::File::CREATE) do |zip|
          helper.write_file('data.json', zip, Pathname.new('subdir')) do |f|
            f.write('nested zip content')
          end
        end

        Zip::File.open(zip_path) do |zip|
          expect(zip.read('subdir/data.json')).to eq('nested zip content')
        end
      end
    end
  end

  # ── write_file – tar archive ───────────────────────────────────────────────

  describe '#write_file (tar archive)' do
    it 'adds a file entry to a Gem::Package::TarWriter archive' do
      Dir.mktmpdir do |dir|
        tar_path = File.join(dir, 'output.tar')
        content = 'tar content here'

        File.open(tar_path, 'wb') do |tar_io|
          Gem::Package::TarWriter.new(tar_io) do |tar|
            helper.write_file('entry.json', tar) { |f| f.write(content) }
          end
        end

        # Read back and verify the entry exists with correct content
        read_content = nil
        File.open(tar_path, 'rb') do |tar_io|
          Gem::Package::TarReader.new(tar_io) do |tar|
            tar.each do |entry|
              read_content = entry.read if entry.full_name == 'entry.json'
            end
          end
        end
        expect(read_content).to eq(content)
      end
    end
  end
end
