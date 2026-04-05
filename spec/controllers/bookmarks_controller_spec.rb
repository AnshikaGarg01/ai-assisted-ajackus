require "rails_helper"

RSpec.describe Api::V1::BookmarksController, type: :request do
  let(:organizer) { create(:user, :organizer) }
  let(:attendee) { create(:user) }
  let(:other_attendee) { create(:user) }
  let(:admin) { create(:user, :admin) }
  let(:event) { create(:event, user: organizer, status: "published", starts_at: 2.weeks.from_now, ends_at: 2.weeks.from_now + 3.hours) }

  def auth_headers(user)
    token = user.generate_jwt
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/bookmarks" do
    it "returns unauthorized without a token" do
      get "/api/v1/bookmarks"

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns forbidden for an organizer" do
      get "/api/v1/bookmarks", headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
    end

    it "returns forbidden for an admin" do
      get "/api/v1/bookmarks", headers: auth_headers(admin)

      expect(response).to have_http_status(:forbidden)
    end

    it "returns an empty list for an attendee with no bookmarks" do
      get "/api/v1/bookmarks", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
      expect(JSON.parse(response.body)).to eq([])
    end

    it "returns the attendee's bookmarks" do
      bookmark = create(:bookmark, user: attendee, event: event)
      create(:bookmark, user: other_attendee, event: event)

      get "/api/v1/bookmarks", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data.length).to eq(1)
      expect(data.first["id"]).to eq(bookmark.id)
      expect(data.first["event"]["id"]).to eq(event.id)
    end
  end

  describe "POST /api/v1/bookmarks" do
    it "returns unauthorized without a token" do
      post "/api/v1/bookmarks", params: { event_id: event.id }

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns forbidden for an organizer" do
      post "/api/v1/bookmarks", params: { event_id: event.id }, headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
    end

    it "returns forbidden for an admin" do
      post "/api/v1/bookmarks", params: { event_id: event.id }, headers: auth_headers(admin)

      expect(response).to have_http_status(:forbidden)
    end

    it "creates a bookmark for an attendee" do
      expect do
        post "/api/v1/bookmarks", params: { event_id: event.id }, headers: auth_headers(attendee)
      end.to change(Bookmark, :count).by(1)

      expect(response).to have_http_status(:created)
      body = JSON.parse(response.body)
      expect(body["event"]["id"]).to eq(event.id)
    end

    it "returns unprocessable entity when bookmarking the same event twice" do
      create(:bookmark, user: attendee, event: event)

      expect do
        post "/api/v1/bookmarks", params: { event_id: event.id }, headers: auth_headers(attendee)
      end.not_to change(Bookmark, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      errors = JSON.parse(response.body)["errors"]
      expect(errors).to be_present
    end
  end

  describe "DELETE /api/v1/bookmarks/:id" do
    it "returns unauthorized without a token" do
      bookmark = create(:bookmark, user: attendee, event: event)

      delete "/api/v1/bookmarks/#{bookmark.id}"

      expect(response).to have_http_status(:unauthorized)
    end

    it "returns forbidden for an organizer" do
      bookmark = create(:bookmark, user: attendee, event: event)

      delete "/api/v1/bookmarks/#{bookmark.id}", headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
    end

    it "returns forbidden for an admin" do
      bookmark = create(:bookmark, user: attendee, event: event)

      delete "/api/v1/bookmarks/#{bookmark.id}", headers: auth_headers(admin)

      expect(response).to have_http_status(:forbidden)
    end

    it "deletes the attendee's own bookmark" do
      bookmark = create(:bookmark, user: attendee, event: event)

      expect do
        delete "/api/v1/bookmarks/#{bookmark.id}", headers: auth_headers(attendee)
      end.to change(Bookmark, :count).by(-1)

      expect(response).to have_http_status(:no_content)
    end

    it "returns not found when deleting another user's bookmark" do
      bookmark = create(:bookmark, user: other_attendee, event: event)

      expect do
        delete "/api/v1/bookmarks/#{bookmark.id}", headers: auth_headers(attendee)
      end.not_to change(Bookmark, :count)

      expect(response).to have_http_status(:not_found)
    end
  end
end
