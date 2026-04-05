require "rails_helper"

RSpec.describe Api::V1::EventsController, type: :request do
  let(:organizer) { create(:user, :organizer) }
  let(:other_organizer) { create(:user, :organizer) }
  let(:attendee) { create(:user) }
  let(:admin) { create(:user, :admin) }

  def auth_headers(user)
    token = user.generate_jwt
    { "Authorization" => "Bearer #{token}" }
  end

  def valid_event_params
    {
      event: {
        title: "Test Event",
        description: "A test event",
        venue: "Test Venue, Mumbai",
        starts_at: 1.week.from_now,
        ends_at: 1.week.from_now + 3.hours,
        category: "conference"
      }
    }
  end

  describe "GET /api/v1/events/:id" do
    let(:event) { create(:event, user: organizer, status: "published", starts_at: 2.weeks.from_now, ends_at: 2.weeks.from_now + 3.hours) }

    it "does not include bookmark_count without authentication" do
      get "/api/v1/events/#{event.id}"

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body).not_to have_key("bookmark_count")
    end

    it "does not include bookmark_count for an authenticated attendee" do
      get "/api/v1/events/#{event.id}", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body).not_to have_key("bookmark_count")
    end

    it "includes bookmark_count for the event owner" do
      create(:bookmark, user: attendee, event: event)
      create(:bookmark, user: create(:user), event: event)

      get "/api/v1/events/#{event.id}", headers: auth_headers(organizer)

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["bookmark_count"]).to eq(2)
    end

    it "does not include bookmark_count when another organizer views the event" do
      create(:bookmark, user: attendee, event: event)

      get "/api/v1/events/#{event.id}", headers: auth_headers(other_organizer)

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body).not_to have_key("bookmark_count")
    end

    it "includes bookmark_count for an admin" do
      create(:bookmark, user: attendee, event: event)

      get "/api/v1/events/#{event.id}", headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      body = JSON.parse(response.body)
      expect(body["bookmark_count"]).to eq(1)
    end
  end

  describe "GET /api/v1/events" do
    it "returns published upcoming events" do
      create(:event, status: "published", starts_at: 1.week.from_now, ends_at: 1.week.from_now + 3.hours)
      create(:event, status: "draft", starts_at: 2.weeks.from_now, ends_at: 2.weeks.from_now + 3.hours)

      get "/api/v1/events"

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data.length).to eq(1)
    end
  end

  describe "POST /api/v1/events" do
    it "returns forbidden for an attendee" do
      post "/api/v1/events", params: valid_event_params, headers: auth_headers(attendee)

      expect(response).to have_http_status(:forbidden)
      expect(JSON.parse(response.body)["error"]).to eq("Forbidden")
    end

    it "creates an event for an organizer" do
      post "/api/v1/events", params: valid_event_params, headers: auth_headers(organizer)

      expect(response).to have_http_status(:created)
    end

    it "creates an event for an admin" do
      post "/api/v1/events", params: valid_event_params, headers: auth_headers(admin)

      expect(response).to have_http_status(:created)
    end
  end

  describe "PATCH /api/v1/events/:id" do
    it "updates an event owned by the organizer" do
      event = create(:event, user: organizer)

      patch "/api/v1/events/#{event.id}",
        params: { event: { title: "Updated Title" } },
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:ok)
      expect(event.reload.title).to eq("Updated Title")
    end

    it "returns forbidden when another organizer updates someone else's event" do
      event = create(:event, user: other_organizer)

      patch "/api/v1/events/#{event.id}",
        params: { event: { title: "Hijacked" } },
        headers: auth_headers(organizer)

      expect(response).to have_http_status(:forbidden)
      expect(event.reload.title).not_to eq("Hijacked")
    end

    it "allows an admin to update another user's event" do
      event = create(:event, user: organizer)

      patch "/api/v1/events/#{event.id}",
        params: { event: { title: "Admin Updated" } },
        headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      expect(event.reload.title).to eq("Admin Updated")
    end
  end

  describe "DELETE /api/v1/events/:id" do
    it "deletes an event owned by the organizer" do
      event = create(:event, user: organizer)

      delete "/api/v1/events/#{event.id}", headers: auth_headers(organizer)

      expect(response).to have_http_status(:no_content)
      expect(Event.find_by(id: event.id)).to be_nil
    end

    it "returns forbidden when another organizer deletes someone else's event" do
      event = create(:event, user: other_organizer)

      expect do
        delete "/api/v1/events/#{event.id}", headers: auth_headers(organizer)
      end.not_to change(Event, :count)

      expect(response).to have_http_status(:forbidden)
      expect(Event.find_by(id: event.id)).to be_present
    end

    it "allows an admin to delete another user's event" do
      event = create(:event, user: organizer)

      delete "/api/v1/events/#{event.id}", headers: auth_headers(admin)

      expect(response).to have_http_status(:no_content)
      expect(Event.find_by(id: event.id)).to be_nil
    end
  end
end
