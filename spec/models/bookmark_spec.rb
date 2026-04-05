require "rails_helper"

RSpec.describe Bookmark, type: :model do
  describe "associations" do
    it { should belong_to(:user) }
    it { should belong_to(:event) }
  end

  describe "validations" do
    it "does not allow the same user to bookmark the same event twice" do
      bookmark = create(:bookmark)
      duplicate = build(:bookmark, user: bookmark.user, event: bookmark.event)

      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:user_id]).to be_present
    end
  end
end
