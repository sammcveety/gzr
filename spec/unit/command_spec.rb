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

require 'gzr/command'
require 'tty-table'

RSpec.describe Gzr::Command do
  let(:command) do
    cmd = described_class.new
    cmd.instance_variable_set(:@options, {})
    cmd
  end

  describe '#field_names' do
    it 'parses simple comma-separated fields' do
      expect(command.field_names('a,b,c')).to eq(%w[a b c])
    end

    it 'parses a single field with no separators' do
      expect(command.field_names('id')).to eq(['id'])
    end

    it 'parses one level of nesting' do
      expect(command.field_names('a,b(c,d)')).to eq(%w[a b.c b.d])
    end

    it 'parses two levels of nesting' do
      expect(command.field_names('a,b(c,d(e,f))')).to eq(%w[a b.c b.d.e b.d.f])
    end

    it 'parses multiple nested groups at the same level' do
      expect(command.field_names('a,b(c,d(e,f)),g')).to eq(%w[a b.c b.d.e b.d.f g])
    end

    it 'handles the real-world folder ls field spec' do
      result = command.field_names('parent_id,id,name,looks(id,title),dashboards(id,title)')
      expect(result).to eq(%w[parent_id id name looks.id looks.title dashboards.id dashboards.title])
    end
  end

  describe '#field_expressions_eval' do
    let(:data) do
      {
        id: 1,
        name: 'foo',
        nested: {
          value: 'bar',
          deep: { leaf: 'baz' }
        },
        tags: %w[a b c]
      }
    end

    it 'resolves simple top-level symbol keys' do
      expect(command.field_expressions_eval(%w[id name], data)).to eq([1, 'foo'])
    end

    it 'resolves a single dotted nested path' do
      expect(command.field_expressions_eval(['nested.value'], data)).to eq(['bar'])
    end

    it 'resolves a two-level dotted path' do
      expect(command.field_expressions_eval(['nested.deep.leaf'], data)).to eq(['baz'])
    end

    it 'returns nil for a missing top-level key' do
      expect(command.field_expressions_eval(['missing'], data)).to eq([nil])
    end

    it 'returns nil when an intermediate key is missing' do
      expect(command.field_expressions_eval(['nested.gone.leaf'], data)).to eq([nil])
    end

    it 'joins array values with newlines' do
      expect(command.field_expressions_eval(['tags'], data)).to eq(["a\nb\nc"])
    end

    it 'returns nil when traversal hits a non-Hash before path is exhausted' do
      expect(command.field_expressions_eval(['id.impossible'], data)).to eq([nil])
    end
  end

  describe '#pairs' do
    it 'pairs equal-length arrays element-by-element' do
      expect(command.pairs([1, 2, 3], ['a', 'b', 'c'])).to eq([[1, 'a'], [2, 'b'], [3, 'c']])
    end

    it 'pads with nil when the first array is shorter' do
      expect(command.pairs([1], ['a', 'b', 'c'])).to eq([[1, 'a'], [nil, 'b'], [nil, 'c']])
    end

    it 'pads with nil when the second array is shorter' do
      expect(command.pairs([1, 2, 3], ['a'])).to eq([[1, 'a'], [2, nil], [3, nil]])
    end

    it 'returns an empty array for two empty inputs' do
      expect(command.pairs([], [])).to eq([])
    end

    it 'appends extra args to every pair' do
      result = command.pairs([1, 2], ['a', 'b'], :x)
      expect(result).to eq([[1, 'a', :x], [2, 'b', :x]])
    end

    it 'appends multiple extra args to every pair' do
      result = command.pairs([1], ['a'], :x, :y)
      expect(result).to eq([[1, 'a', :x, :y]])
    end

    it 'yields each pair to a block and collects results' do
      result = command.pairs([1, 2], ['a', 'b']) { |pair| pair.join(':') }
      expect(result).to eq(['1:a', '2:b'])
    end
  end

  describe '#render_csv' do
    let(:table) do
      TTY::Table.new(header: %w[id name], rows: [[1, 'foo'], [2, 'bar']])
    end

    it 'renders header and data rows with quoted values' do
      lines = command.render_csv(table).split(/\r\n/)
      expect(lines[0]).to eq('"id","name"')
      expect(lines[1]).to eq('"1","foo"')
      expect(lines[2]).to eq('"2","bar"')
    end

    it 'omits the header row when the :plain option is set' do
      command.instance_variable_set(:@options, { plain: true })
      lines = command.render_csv(table).split(/\r\n/)
      expect(lines[0]).to eq('"1","foo"')
      expect(lines[1]).to eq('"2","bar"')
    end

    it 'escapes embedded double quotes by doubling them' do
      t = TTY::Table.new(header: ['val'], rows: [['say "hello"']])
      lines = command.render_csv(t).split(/\r\n/)
      expect(lines[1]).to eq('"say ""hello"""')
    end

    it 'produces CRLF line endings throughout' do
      result = command.render_csv(table)
      expect(result).to include("\r\n")
      expect(result).not_to match(/(?<!\r)\n/)
    end

    it 'renders an unquoted empty field for nil cell values' do
      t = TTY::Table.new(header: ['a', 'b'], rows: [[nil, 'x']])
      lines = command.render_csv(t).split(/\r\n/)
      expect(lines[1]).to eq(',"x"')
    end
  end
end
