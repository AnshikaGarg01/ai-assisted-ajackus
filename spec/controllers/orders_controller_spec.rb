require "rails_helper"

RSpec.describe Api::V1::OrdersController, type: :request do
  let(:organizer) { create(:user, :organizer) }
  let(:attendee) { create(:user) }
  let(:other_attendee) { create(:user) }
  let(:admin) { create(:user, :admin) }
  let(:event) { create(:event, user: organizer, status: "published", starts_at: 2.weeks.from_now, ends_at: 2.weeks.from_now + 3.hours) }

  def auth_headers(user)
    token = user.generate_jwt
    { "Authorization" => "Bearer #{token}" }
  end

  describe "GET /api/v1/orders" do
    it "returns only the current user's orders for an attendee" do
      create(:order, user: attendee, event: event)
      create(:order, user: other_attendee, event: event)

      get "/api/v1/orders", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data.length).to eq(1)
    end

    it "returns all orders for an admin" do
      create(:order, user: attendee, event: event)
      create(:order, user: other_attendee, event: event)

      get "/api/v1/orders", headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      data = JSON.parse(response.body)
      expect(data.length).to eq(2)
    end
  end

  describe "GET /api/v1/orders/:id" do
    it "returns order details for the owner" do
      order = create(:order, user: attendee, event: event)

      get "/api/v1/orders/#{order.id}", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
    end

    it "returns forbidden when another user requests the order" do
      order = create(:order, user: attendee, event: event)

      get "/api/v1/orders/#{order.id}", headers: auth_headers(other_attendee)

      expect(response).to have_http_status(:forbidden)
      expect(JSON.parse(response.body)["error"]).to eq("Forbidden")
    end

    it "allows an admin to view another user's order" do
      order = create(:order, user: attendee, event: event)

      get "/api/v1/orders/#{order.id}", headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "POST /api/v1/orders/:id/cancel" do
    it "cancels a pending order for the owner" do
      order = create(:order, user: attendee, event: event, status: "pending")

      post "/api/v1/orders/#{order.id}/cancel", headers: auth_headers(attendee)

      expect(response).to have_http_status(:ok)
      expect(order.reload.status).to eq("cancelled")
    end

    it "returns forbidden when another user tries to cancel" do
      order = create(:order, user: attendee, event: event, status: "pending")

      post "/api/v1/orders/#{order.id}/cancel", headers: auth_headers(other_attendee)

      expect(response).to have_http_status(:forbidden)
      expect(order.reload.status).to eq("pending")
    end

    it "allows an admin to cancel another user's pending order" do
      order = create(:order, user: attendee, event: event, status: "pending")

      post "/api/v1/orders/#{order.id}/cancel", headers: auth_headers(admin)

      expect(response).to have_http_status(:ok)
      expect(order.reload.status).to eq("cancelled")
    end
  end
end
