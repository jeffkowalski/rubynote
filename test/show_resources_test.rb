# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require_relative '../rubynote'

class ShowResourcesTest < Minitest::Test
  NoteMetadata = Struct.new(:guid, :title)
  SearchResult = Struct.new(:notes, :totalNotes)

  class FakeNoteStore
    attr_reader :calls

    def initialize
      @calls = []
    end

    def findNotesMetadata(_token, _filter, _offset, _count, _spec)
      SearchResult.new([NoteMetadata.new('note-guid', 'scan.pdf')], 1)
    end

    def getNoteContent(_token, _guid)
      '<en-note><en-media hash="abc" type="application/pdf"/></en-note>'
    end

    def getNoteSearchText(_token, guid, note_only, tokenize_for_indexing)
      @calls << [:getNoteSearchText, guid, note_only, tokenize_for_indexing]
      'CASH IN LIEU OF .25 SHARES'
    end

    def getNote(_token, guid, with_content, with_resources_data, with_recognition, with_alternate_data)
      @calls << [:getNote, guid, with_content, with_resources_data, with_recognition, with_alternate_data]
      FullNote.new([
                     Resource.new(ResourceData.new("%PDF-one\x00\xFF".b), 'application/pdf', ResourceAttributes.new('../statement.pdf')),
                     Resource.new(ResourceData.new('second'.b), 'image/png', ResourceAttributes.new(nil))
                   ])
    end
  end

  FullNote = Struct.new(:resources)
  Resource = Struct.new(:data, :mime, :attributes)
  ResourceData = Struct.new(:body)
  ResourceAttributes = Struct.new(:fileName)

  def setup
    store = FakeNoteStore.new
    @store = store
    Rubynote.class_eval do
      define_method(:note_store) { store }
    end
  end

  def test_show_search_text_prints_note_and_resource_search_text
    out, = capture_io { Rubynote_CLI.start(['show', '--query', 'anything', '--search-text']) }
    assert_equal "CASH IN LIEU OF .25 SHARES\n", out
    assert_equal [[:getNoteSearchText, 'note-guid', false, false]], @store.calls
  end

  def test_show_save_resources_writes_each_attachment_into_directory
    Dir.mktmpdir do |dir|
      out, = capture_io { Rubynote_CLI.start(['show', '--query', 'anything', '--save-resources', dir]) }
      named = File.join(dir, 'statement.pdf')
      unnamed = File.join(dir, Digest::MD5.hexdigest('second'))
      assert_equal "%PDF-one\x00\xFF".b, File.binread(named)
      assert_equal 'second'.b, File.binread(unnamed)
      assert_equal "#{named}\n#{unnamed}\n", out
      assert_equal [[:getNote, 'note-guid', false, true, false, false]], @store.calls
    end
  end
end
